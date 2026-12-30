#!/usr/bin/env bash
# observability-watchdog.sh - external deadman for the monitoring pipeline.
#
# The pipeline cannot alert on its own death: vmalert, alertmanager and
# VictoriaMetrics share a fate on one VM. This script runs on that same host
# but checks the pipeline from OUTSIDE the containers (freshness + health),
# and pages ntfy (and optionally Telegram) when it is gone.
#
# Always exits 0: a systemd timer must not flap; alerting is ntfy's job.
set -u

VM_WRITE_URL="${VM_WRITE_URL:-http://127.0.0.1:8428/api/v1/write}"
VM_QUERY_URL="${VM_QUERY_URL:-http://127.0.0.1:8428}"
VL_URL="${VL_URL:-}"
NTFY_URL="${NTFY_URL:-}"
FRESH_MAX="${FRESH_MAX:-3600}"        # seconds without any sample = stalled
FAIL_THRESHOLD="${FAIL_THRESHOLD:-3}" # 3 × 5 min cadence = 15 min debounce
REMIND="${REMIND:-3600}"              # re-alert at most hourly while down
STATE_DIR="${STATE_DIR:-/tmp/estate-watchdog}"
TELEGRAM_TOKEN_FILE="${TELEGRAM_TOKEN_FILE:-}"
TELEGRAM_CHAT_ID="${TELEGRAM_CHAT_ID:-}"

if ! mkdir -p "$STATE_DIR" 2>/dev/null; then
    STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/estate-watchdog"
    mkdir -p "$STATE_DIR"
fi

exec 9>"$STATE_DIR/lock"
flock -n 9 || exit 0

now=$(date +%s)
fails=$(cat "$STATE_DIR/consecutive_failures" 2>/dev/null || echo 0)
last_alert=$(cat "$STATE_DIR/last_alert_epoch" 2>/dev/null || echo 0)
problems=()

send_alert() {
    if [ -n "${NTFY_URL:-}" ]; then
        curl -s --max-time 10 -H "Title: observability deadman" -H "Tags: warning" \
            -d "$1" "$NTFY_URL" >/dev/null 2>&1 || true
    fi
    if [ -r "${TELEGRAM_TOKEN_FILE:-}" ]; then
        local token
        token=$(cat "$TELEGRAM_TOKEN_FILE")
        curl -s --max-time 10 -X POST "https://api.telegram.org/bot${token}/sendMessage" \
            -d chat_id="${TELEGRAM_CHAT_ID:-}" -d text="$1" >/dev/null 2>&1 || true
    fi
}

# 1. Liveness of the write path: a POST with an empty body must be answered
#    by VM itself (204 = accepted-empty, 400 = bad body, 401 = auth). Anything
#    else, especially 000, means the container is dead or not listening.
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 -X POST "$VM_WRITE_URL" 2>/dev/null)
code=${code:-000}
case "$code" in
    200|204|400|401) ;;
    000) problems+=("write path unreachable: $VM_WRITE_URL") ;;
    *) problems+=("write path unexpected HTTP $code: $VM_WRITE_URL") ;;
esac

# 2. Freshness: a VM that is up but receives nothing is still an outage.
if curl -fsS --max-time 5 "$VM_QUERY_URL/health" >/dev/null 2>&1; then
    fresh=$(curl -fsS --max-time 10 --get "$VM_QUERY_URL/api/v1/query" \
        --data-urlencode 'query=time() - max(timestamp(up))' 2>/dev/null \
        | sed -n 's/.*"value":\[[^,]*, *"\([0-9.]*\)".*/\1/p')
    if [[ -z "$fresh" ]]; then
        problems+=("query API has no 'up' series (nothing ingested yet)")
    elif awk -v f="$fresh" -v m="$FRESH_MAX" 'BEGIN{exit !(f>m)}'; then
        problems+=("no new samples for ${fresh%.*}s (threshold ${FRESH_MAX}s)")
    fi
else
    echo "$(date -Is) query URL unreachable ($VM_QUERY_URL) - freshness skipped"
fi

# 3. VictoriaLogs, when configured (LAN-only for now).
if [[ -n "$VL_URL" ]] && ! curl -fsS --max-time 10 "$VL_URL/health" >/dev/null 2>&1; then
    problems+=("VictoriaLogs unreachable: $VL_URL")
fi

if (( ${#problems[@]} > 0 )); then
    fails=$((fails + 1))
    echo "$fails" > "$STATE_DIR/consecutive_failures"
    echo "$(date -Is) failure $fails: ${problems[*]}"
    if (( fails >= FAIL_THRESHOLD && now - last_alert >= REMIND )); then
        send_alert "⚠️ observability DOWN on $(hostname): ${problems[*]}"
        echo "$now" > "$STATE_DIR/last_alert_epoch"
    fi
else
    if (( fails >= FAIL_THRESHOLD )); then
        send_alert "✅ observability recovered on $(hostname): VictoriaMetrics write path healthy"
    fi
    echo 0 > "$STATE_DIR/consecutive_failures"
    echo "$(date -Is) ok"
fi
