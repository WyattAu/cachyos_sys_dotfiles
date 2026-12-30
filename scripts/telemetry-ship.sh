#!/bin/bash
# telemetry-ship — daily: push estate runtime state to the hosting01
# telemetry lake (ADR round-13 item 1: continuous observability surface).
set -uo pipefail
HOST_TAG="$(hostname)"
DEST="root@192.168.0.120"
KEY="$HOME/.config/opencode/keys/hosting01-deploy-ed25519"
LOG="$HOME/.local/state/estate-registries/ship.log"
mkdir -p "$(dirname "$LOG")"

ssh -i "$KEY" -o ConnectTimeout=8 "$DEST" \
    "mkdir -p /root/estate-telemetry/$HOST_TAG/state /root/estate-telemetry/$HOST_TAG/registries" \
    2>/dev/null || { echo "$(date -Is) skip: hosting01 unreachable" >> "$LOG"; exit 0; }

rsync -a --delete -e "ssh -i $KEY" \
    "$HOME/.local/state/estate-registries/" \
    "$DEST:/root/estate-telemetry/$HOST_TAG/state/" 2>/dev/null
rsync -a -e "ssh -i $KEY" \
    "$HOME/dev/src/github.com/WyattAu/estate-registries/graph" \
    "$HOME/dev/src/github.com/WyattAu/estate-registries/incidents/aggregate.json" \
    "$HOME/dev/src/github.com/WyattAu/estate-registries/velocity" \
    "$DEST:/root/estate-telemetry/$HOST_TAG/registries/" 2>/dev/null

echo "$(date -Is) shipped state+registries envelopes" >> "$LOG"
exit 0
