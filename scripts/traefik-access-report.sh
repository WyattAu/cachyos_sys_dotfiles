#!/usr/bin/env bash
# traefik-access-report.sh — mine the proxy access log without a log store.
#
# Aggregates the last WINDOW of traefik access log lines on the remote host:
# request count, status classes, error codes, routers, backends and paths.
# Runs the aggregation remotely so only the summary crosses the wire.
#
# Usage: traefik-access-report.sh
# Env:   REMOTE_HOST, REMOTE_KEY, CONTAINER, WINDOW
set -u

REMOTE_HOST="${REMOTE_HOST:-wyatt@192.168.0.136}"
REMOTE_KEY="${REMOTE_KEY:-$HOME/.config/opencode/keys/hosting01-deploy-ed25519}"
export CONTAINER="${CONTAINER:-proxy-traefik}"
export WINDOW="${WINDOW:-24h}"

ssh -i "$REMOTE_KEY" -o BatchMode=yes -o ConnectTimeout=10 "$REMOTE_HOST" 'bash -s' -- "$CONTAINER" "$WINDOW" <<'REMOTE'
set -u
CONTAINER="${1:-proxy-traefik}"
WINDOW="${2:-24h}"
sudo -n docker logs --since "$WINDOW" "$CONTAINER" 2>&1 \
| awk -F'"' '
/ - - \[/ {
    n++
    split($3, s, " "); code = s[1]
    print "status " substr(code, 1, 1) "xx"
    if (code + 0 >= 400) print "error " code
    router = $7; gsub(/^ +| +$/, "", router); print "router " router
    backend = $9; gsub(/^ +| +$/, "", backend); print "backend " backend
    split($2, r, " "); path = r[2]; sub(/\?.*/, "", path); print "path " path
}
END { print "total " n }
' | sort | uniq -c | sort -rn | head -40
REMOTE
