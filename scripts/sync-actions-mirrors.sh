#!/usr/bin/env bash
# Re-sync the Forgejo actions/* mirrors (checkout, cache) from GitHub.
# GitHub is upstream; Forgejo mirrors live at git@forgejo:actions/<name>.git.
# They exist because Forgejo Actions cannot resolve github.com action refs.
# Monthly: sync-actions-mirrors.timer (first Monday 09:00).
set -euo pipefail

MIRROR_DIR=/fast/action-mirrors
FAILED=0

for name in checkout cache; do
  dir="$MIRROR_DIR/$name.git"
  if [ ! -d "$dir" ]; then
    mkdir -p "$MIRROR_DIR"
    echo "clone: actions/$name"
    git clone -q --mirror "https://github.com/actions/$name.git" "$dir"
  fi
  git -C "$dir" fetch --prune -q origin
  # Branches + tags only: GitHub refs/pull/* are rejected by Forgejo.
  if git -C "$dir" push -q "git@forgejo:actions/$name.git" \
       'refs/heads/*:refs/heads/*' 'refs/tags/*:refs/tags/*' 2>&1; then
    echo "synced: actions/$name"
  else
    echo "FAILED: actions/$name" >&2
    FAILED=1
  fi
done
exit $FAILED
