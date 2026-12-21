#!/bin/bash
# gate-inventory.sh - every gate in the estate, where it lives, when it last fired.
# Gates cost attention forever; this inventory is how one gets justified or deleted
# (round-2 item: gate budget with expiry). Read-only; safe any time.
# 2026-12-21.
set -u
echo "## Gate inventory $(date +%F)"
echo
echo "### sys-check checks"
grep -oE 'echo "  [✓✗-] [^"]*"' ~/.local/share/chezmoi/scripts/sys-check 2>/dev/null | \
  sed -E 's/echo "  //; s/"$//' | sort -u | head -40
echo
echo "### user timers (their services are gates when they page/fail)"
systemctl --user list-timers --all --no-pager 2>/dev/null | awk 'NR>1 && NF {printf "%-28s next=%s %s\n", $NF, $(NF-4), $(NF-3)}' | head -20
echo
echo "### system timers"
systemctl list-timers --all --no-pager 2>/dev/null | awk 'NR>1 && NF {printf "%-28s next=%s %s\n", $NF, $(NF-4), $(NF-3)}' | grep -vE "systemd|fstrim|man-db|logrotate|updatedb|plocate|snapper" | head -10
echo
echo "### git hooks"
ls -la ~/.config/git/hooks/ 2>/dev/null | awk 'NR>3 {print $NF}'
echo
echo "### per-repo pre-commit hooks (first 10)"
find ~/dev/src -maxdepth 4 -path "*/.git/hooks/pre-commit" -type f 2>/dev/null | head -10 | sed 's|/\.git/hooks/pre-commit||'
