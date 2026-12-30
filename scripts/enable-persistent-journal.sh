#!/bin/bash
# enable-persistent-journal.sh - one-shot: make journald survive reboots.
# Without this, every crash diagnosis is blind (volatile journal dies with
# the boot - the reason the 2026-12-28 morning crash has no evidence).
set -euo pipefail
mkdir -p /var/log/journal
sed -i 's/^#\?Storage=.*/Storage=persistent/' /etc/systemd/journald.conf
grep -q "^Storage=" /etc/systemd/journald.conf || echo "Storage=persistent" >> /etc/systemd/journald.conf
systemctl restart systemd-journald
echo "journald: Storage=persistent ✓  (next crash will leave full evidence)"
