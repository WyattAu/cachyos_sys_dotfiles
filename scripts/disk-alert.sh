#!/usr/bin/env bash
# Alert when root btrfs usage crosses thresholds. Runs as user timer.
set -u
PCT=$(df --output=pcent / | tail -1 | tr -dc '0-9')
HOST=$(hostname)
if [ "$PCT" -ge 95 ]; then
  echo "$(date -Is) CRITICAL: root fs at ${PCT}% on $HOST"
  logger -p user.crit -t disk-alert "root fs ${PCT}% FULL on $HOST - ENOSPC imminent"
  notify-send -u critical -t 0 "DISK ${PCT}%" "Root filesystem nearly full - clean now or ENOSPC will wedge the box" 2>/dev/null
elif [ "$PCT" -ge 90 ]; then
  echo "$(date -Is) WARNING: root fs at ${PCT}% on $HOST"
  logger -p user.warning -t disk-alert "root fs at ${PCT}% on $HOST"
  notify-send -u normal -t 10000 "Disk ${PCT}%" "Root filesystem filling up - plan cleanup" 2>/dev/null
else
  echo "$(date -Is) ok: ${PCT}%"
fi
