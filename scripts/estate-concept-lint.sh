#!/bin/bash
# estate-concept-lint — weekly redundancy candidates queue (EP-8).
# Canonical lint logic lives in WyattAu/estate-registries lint/lint.py;
# this wrapper adds fleet deployment guards (hosts without the dev tree
# skip silently) and a state log.
set -uo pipefail
REPO="$HOME/dev/src/github.com/WyattAu/estate-registries"
LOG="$HOME/.local/state/estate-registries/lint.log"
mkdir -p "$(dirname "$LOG")"
if [[ ! -d "$REPO" ]]; then
    echo "$(date -Is) skip: registries not deployed on this host" >> "$LOG"
    exit 0
fi
echo "$(date -Is) concept-lint start" >> "$LOG"
python3 "$REPO/lint/lint.py" >> "$LOG" 2>&1
rc=$?
echo "$(date -Is) concept-lint rc=$rc" >> "$LOG"
# Candidates are not failures — the queue is the artifact.
exit 0
