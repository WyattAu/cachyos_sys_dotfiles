#!/usr/bin/env bash
# cardinality-report.sh — series/stream ledger for the observability estate.
#
# Prints the active-series count of the central VictoriaMetrics, the top
# metric families and label names by series, and the VictoriaLogs log/stream
# counts. With --check it exits non-zero when a budget is exceeded, so a
# timer or CI job can gate on it.
#
# Usage: cardinality-report.sh [--check]
# Env:   VM_URL, VL_URL, VM_SERIES_BUDGET, VL_STREAM_BUDGET
set -u

VM_URL="${VM_URL:-http://192.168.0.110:8428}"
VL_URL="${VL_URL:-http://192.168.0.110:9428}"
VM_SERIES_BUDGET="${VM_SERIES_BUDGET:-100000}"
VL_STREAM_BUDGET="${VL_STREAM_BUDGET:-500}"

check=0
[ "${1:-}" = "--check" ] && check=1
fail=0

echo "== VictoriaMetrics ($VM_URL) =="
vm_json=$(curl -fsS --max-time 10 "$VM_URL/api/v1/status/tsdb?topN=12" 2>/dev/null) || {
    echo "unreachable"
    exit 2
}
printf '%s' "$vm_json" | VM_SERIES_BUDGET="$VM_SERIES_BUDGET" python3 -c '
import json, os, sys
d = json.load(sys.stdin)["data"]
budget = int(os.environ["VM_SERIES_BUDGET"])
total = d["totalSeries"]
pairs = d["totalLabelValuePairs"]
print(f"total series: {total} (budget {budget}, {100 * total / budget:.1f}%)")
print(f"label-value pairs: {pairs}")
print("top metrics by series:")
for m in d["seriesCountByMetricName"][:10]:
    value, name = m["value"], m["name"]
    print(f"  {value:>7}  {name}")
print("top label names by value count:")
for l in d.get("labelValueCountByLabelName", [])[:8]:
    value, name = l["value"], l["name"]
    print(f"  {value:>7}  {name}")
if total > budget:
    print("OVER BUDGET")
    sys.exit(1)
' || fail=1

echo
echo "== VictoriaLogs ($VL_URL) =="
vl_stats=$(curl -fsS --max-time 10 "$VL_URL/select/logsql/query" \
    -d 'query=* | stats count() logs, count_uniq(_stream) streams' 2>/dev/null)
if [ -z "$vl_stats" ]; then
    echo "unreachable or no data"
    fail=1
else
    printf '%s' "$vl_stats" | VL_STREAM_BUDGET="$VL_STREAM_BUDGET" python3 -c '
import json, os, sys
d = json.loads(sys.stdin.readline())
logs = int(d.get("logs", 0))
streams = int(d.get("streams", 0))
budget = int(os.environ["VL_STREAM_BUDGET"])
print(f"logs: {logs}, streams: {streams} (budget {budget})")
if streams > budget:
    print("OVER BUDGET")
    sys.exit(1)
' || fail=1
fi

[ "$check" -eq 1 ] && exit "$fail"
exit 0
