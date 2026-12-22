#!/usr/bin/env bash
# break-glass-inventory.sh — what you would still have access to if the
# normal paths (tunnel, NAS SSH, workstation) disappeared tomorrow.
#
# Read-only. Lists access material by NAME/fingerprint only (never contents),
# the encryption surfaces, rescue media, and the gaps that need a human.
# Run it after any key or host change, and before trusting a DR plan.
set -u

gaps=0
gap() { echo "  GAP: $*"; gaps=$((gaps + 1)); }

echo "== SSH keys =="
now=$(date +%s)
for pub in "$HOME"/.ssh/*.pub "$HOME"/.config/opencode/keys/*.pub; do
    [ -e "$pub" ] || continue
    fp=$(ssh-keygen -lf "$pub" 2>/dev/null | awk '{print $2}') || continue
    age=$(( (now - $(stat -c %Y "$pub")) / 86400 ))
    echo "  $(basename "$pub")  ${age}d  $fp"
done
[ -e "$HOME/.ssh/id_ed25519_ferro_test" ] || gap "NAS key missing"
[ -e "$HOME/.config/opencode/keys/hosting01-deploy-ed25519" ] || gap "hosting01 deploy key missing"

echo "== Encrypted storage =="
if [ -r /etc/crypttab ]; then
    while read -r name device _; do
        case "$name" in ''|'#'*) continue ;; esac
        echo "  crypttab: $name ($device)"
    done < /etc/crypttab
elif [ -e /etc/crypttab ]; then
    echo "  /etc/crypttab exists but is not readable as $(id -un) (rerun with sudo)"
else
    echo "  no /etc/crypttab on this host"
fi
for key in "$HOME"/.ssh/break_glass* "$HOME"/.config/opencode/keys/break-glass*; do
    [ -e "$key" ] && echo "  break-glass key: $(basename "$key")"
done

echo "== Rescue media =="
removable=$(lsblk -dno NAME,RM,SIZE 2>/dev/null | awk '$2==1 {print $1" "$3}' | head -5)
if [ -n "$removable" ]; then
    echo "  removable devices: $removable"
else
    gap "no removable device attached (rescue USB not verified)"
fi
command -v ventoy >/dev/null 2>&1 && echo "  ventoy available" || echo "  ventoy not on PATH"

echo "== Recovery docs =="
sis="$HOME/dev/src/github.com/WyattAu/SimpleInfrastructureStack"
[ -f "$sis/REBUILD.md" ] && echo "  REBUILD.md present" || gap "no REBUILD.md runbook found"

echo "== Vault unseal material =="
if [ -e "$HOME/.local/share/chezmoi/scripts/vault-unseal.sh" ]; then
    echo "  unseal script present; key location is operator-held (not checked)"
else
    gap "vault unseal script missing"
fi

echo
if [ "$gaps" -eq 0 ]; then
    echo "No gaps detected by this inventory (a real drill is still required)."
else
    echo "$gaps gap(s) need a human decision."
fi
exit 0
