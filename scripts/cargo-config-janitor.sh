#!/bin/bash
# cargo-config-janitor — auto-revert clobbered .cargo/config.toml files.
#
# The clobber signature (seen 2026-12-15 ×9, recurred 2026-12-16 ×8):
# an agent writes `.cargo/config.toml` with a workstation-absolute
# target-dir into a repo whose HEAD copy is clean (aliases etc.).
# sys-check detects hourly; the fleet pre-commit hook blocks commits;
# this janitor closes the loop by restoring HEAD when — and only when —
# the exact signature matches:
#   - .cargo/config.toml tracked at HEAD
#   - worktree copy contains a /home/ absolute path
#   - HEAD copy does NOT contain one (so the violation is a local write)
# Legitimate local edits (aliases, env) without /home/ paths are untouched.
set -u
DEV_TREE="$HOME/dev/src/github.com/WyattAu"
LOG_TAG="cargo-config-janitor"
fixed=0
for d in "$DEV_TREE"/*/; do
    [[ -d "$d/.git" || -f "$d/.git" ]] || continue
    f=".cargo/config.toml"
    git -C "$d" ls-files --error-unmatch "$f" >/dev/null 2>&1 || continue
    # signature: worktree has /home/, HEAD does not
    grep -q "/home/" "$d/$f" 2>/dev/null || continue
    if git -C "$d" show "HEAD:$f" 2>/dev/null | grep -q "/home/"; then
        continue  # committed violation — hook territory, not janitor
    fi
    if git -C "$d" checkout -- "$f" 2>/dev/null; then
        echo "$(date -u +%FT%TZ) reverted clobber in $(basename "$d")" | systemd-cat -t "$LOG_TAG" -p info 2>/dev/null || echo "$(date -u +%FT%TZ) reverted $d"
        fixed=$((fixed + 1))
    else
        echo "$(date -u +%FT%TZ) FAILED to revert $(basename "$d")" | systemd-cat -t "$LOG_TAG" -p err 2>/dev/null
    fi
done
[ "$fixed" -gt 0 ] && echo "$LOG_TAG: reverted $fixed clobber(s)"
exit 0
