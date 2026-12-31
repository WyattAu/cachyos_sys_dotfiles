#!/bin/bash
# eventbusd-health - watchdog probe: restart the bus when healthz stops
# answering (watchdogs over hope: intention is not a mechanism).
# Installed as a systemd user timer running every 5 minutes.
set -u

URL="${EVENTBUSD_URL:-http://127.0.0.1:9004}"

if curl -sf --max-time 5 "$URL/healthz" >/dev/null 2>&1; then
  exit 0
fi

# One retry after a grace pause (a restart in progress is not a failure).
sleep 10
if curl -sf --max-time 5 "$URL/healthz" >/dev/null 2>&1; then
  exit 0
fi

echo "eventbusd-health: healthz down twice; restarting eventbusd" >&2
systemctl --user restart eventbusd.service
sleep 5
if curl -sf --max-time 5 "$URL/healthz" >/dev/null 2>&1; then
  echo "eventbusd-health: restarted OK" >&2
  exit 0
fi
echo "eventbusd-health: restart did not recover healthz; check journalctl --user -u eventbusd" >&2
exit 1
