#!/bin/bash
# nas-backup.sh — nightly rsync of irreplaceable state to TrueNAS (192.168.0.110).
# flock-guarded so the nightly timer never overlaps a running manual sync.
set -uo pipefail
LOCK=/tmp/opencode/nas-backup.lock
LOG=/fast/nas-backup.log
KEY=/home/wyatt/.ssh/id_ed25519_ferro_test
exec 9>"$LOCK"
flock -n 9 || { echo "$(date '+%F %T') another sync running, skipped" >> "$LOG"; exit 0; }

SRC=(
  /fast/data
  /home/wyatt/dev/src
  /home/wyatt/win-backup
  /home/wyatt/.local/share/opencode
  /home/wyatt/.config
  /home/wyatt/.ssh
)
EX=(
  --exclude='*.target' --exclude='target/' --exclude='node_modules/'
  --exclude='.venv' --exclude='venvs/' --exclude='*.profraw'
  --exclude='.lake' --exclude='dist/' --exclude='*.zst'
)
DEST=truenas_admin@192.168.0.110:/mnt/pool_HDD_x2/wyattdesk-backups/

echo "$(date '+%F %T') nightly backup start" >> "$LOG"
for s in "${SRC[@]}"; do
  rsync -a --delete "${EX[@]}" -e "ssh -i $KEY -o ConnectTimeout=20" "$s" \
    "$DEST/$(basename "$s")/" >> "$LOG" 2>&1
done
echo "$(date '+%F %T') nightly backup done: $(df -h /fast / | tail -2 | tr '\n' ' ')" >> "$LOG"
touch /fast/nas-backup.ok
