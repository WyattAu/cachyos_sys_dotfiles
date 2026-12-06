#!/usr/bin/env bash
# Alert when root free space crosses thresholds. Runs as user timer.
# Absolute-GB thresholds (percentage thresholds don't scale across disk
# sizes; disk-janitor uses the same absolute model: <25G pressured, <10G
# emergency). Override via env: WARN_FREE, CRIT_FREE.
set -u
WARN_FREE="${WARN_FREE:-60}"
CRIT_FREE="${CRIT_FREE:-25}"
FREE=$(df -BG --output=avail / | tail -1 | tr -dc '0-9')
HOST=$(hostname)
if [ "$FREE" -lt "$CRIT_FREE" ]; then
  echo "$(date -Is) CRITICAL: root fs ${FREE}G free on $HOST"
  logger -p user.crit -t disk-alert "root fs ${FREE}G free on $HOST - ENOSPC imminent"
  notify-send -u critical -t 0 "DISK ${FREE}G free" "Root filesystem nearly full - clean now or ENOSPC will wedge the box" 2>/dev/null
elif [ "$FREE" -lt "$WARN_FREE" ]; then
  echo "$(date -Is) WARNING: root fs ${FREE}G free on $HOST"
  logger -p user.warning -t disk-alert "root fs ${FREE}G free on $HOST"
  notify-send -u normal -t 10000 "Disk ${FREE}G free" "Root filesystem filling up - plan cleanup" 2>/dev/null
else
  echo "$(date -Is) ok: ${FREE}G free"
fi
