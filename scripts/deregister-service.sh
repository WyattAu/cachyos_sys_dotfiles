#!/bin/bash
# deregister-service.sh <serve-pid>
# Removes ~/.local/state/opencode/service.json only if it still points at
# this serve (a newer serve may have re-registered over it).
set -u
pid=${1:?pid}
f=$HOME/.local/state/opencode/service.json
[ -f "$f" ] || exit 0
cur=$(python3 -c "import json;print(json.load(open('$f')).get('pid',''))" 2>/dev/null || true)
if [ "$cur" = "$pid" ]; then
  rm -f "$f" && echo "deregistered serve pid $pid"
fi
