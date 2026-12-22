#!/usr/bin/env bash
# alert-quality-report.sh — which alerts actually fire, how often, how long.
#
# Reads vmalert's own ALERTS series back from VictoriaMetrics over a window
# and reports per alertname: firing episodes, series-seconds in firing state
# and current firing series. MTTR proxy = series-seconds / episodes.
# A rule that never fires is dormant; one that fires constantly is either
# load-bearing or noise, and this table is how you tell them apart.
#
# Usage: alert-quality-report.sh
# Env:   VM_URL (default the estate VictoriaMetrics), WINDOW (default 30d)
set -u

VM_URL="${VM_URL:-http://192.168.0.136:8428}"
WINDOW="${WINDOW:-30d}"

python3 - "$VM_URL" "$WINDOW" <<'PY'
import json, sys, urllib.parse, urllib.request

vm, window = sys.argv[1], sys.argv[2]

def query(expr):
    url = f"{vm}/api/v1/query?" + urllib.parse.urlencode({"query": expr})
    with urllib.request.urlopen(url, timeout=15) as r:
        return json.load(r)["data"]["result"]

def by_alert(expr):
    out = {}
    for m in query(expr):
        name = m["metric"].get("alertname", "-")
        out[name] = out.get(name, 0.0) + float(m["value"][1])
    return out

try:
    episodes = by_alert(f'sum by (alertname) (changes(ALERTS{{alertstate="firing"}}[{window}]))')
    # Subquery at 1m resolution counts firing MINUTES (stale series drop out).
    firing = by_alert(
        f'sum by (alertname) (sum_over_time((ALERTS{{alertstate="firing"}} > 0)[{window}:1m]))')
    current = by_alert('count by (alertname) (ALERTS{alertstate="firing"})')
except OSError as e:
    print(f"cannot query {vm}: {e}", file=sys.stderr)
    sys.exit(2)

names = sorted(set(episodes) | set(firing) | set(current),
               key=lambda n: episodes.get(n, 0), reverse=True)
print(f"{'alertname':<40} {'episodes':>8} {'fire-h':>8} {'now':>4} {'sec/ep':>8}")
for n in names:
    ep = episodes.get(n, 0.0)
    secs_firing = firing.get(n, 0.0) * 60
    mttr = secs_firing / ep if ep else 0
    print(f"{n:<40} {ep:>8.0f} {secs_firing / 3600:>8.1f} {current.get(n, 0):>4.0f} {mttr:>8.0f}")
print(f"\nwindow {window}: {len(names)} alert names fired")
PY
