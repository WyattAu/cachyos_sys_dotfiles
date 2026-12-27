#!/usr/bin/env bash
# standards-refresh: device-side freshness for the standards estate.
# Pulls standards-dist, rebuilds projections when canon moved, syncs the
# wyattau-* skill copies OpenCode loads, and stamps a freshness marker
# sys-check asserts. Complements the push-side dist CI (refresh.yml).
# Runs from standards-refresh.timer (every 30 min).
set -uo pipefail
DIST="$HOME/.local/share/standards-dist"
SKILLS="$HOME/.config/opencode/skills"
MARKER="$HOME/.local/state/standards-refresh/last-refresh"
STATE_DIR="$(dirname "$MARKER")"
mkdir -p "$STATE_DIR"

fail() { echo "standards-refresh: FAIL: $*" >&2; exit 1; }

[ -d "$DIST/.git" ] || fail "no dist clone at $DIST"

git -C "$DIST" pull --ff-only origin main -q || fail "dist pull"

cd "$DIST" || fail "cd dist"
if ! ./build.sh --check >/dev/null 2>&1; then
    # Canon moved past the pins: rebuild from the local canon checkouts.
    if ./build.sh >/dev/null 2>&1; then
        if ! git diff --quiet || ! git diff --cached --quiet; then
            git add -A
            git commit -q -m "rebuild: projections from canon (device refresh $(date +%Y-%m-%dT%H:%M))" || fail "dist commit"
            git push -q origin HEAD 2>/dev/null || echo "standards-refresh: dist push deferred (lease/hook)" >&2
        fi
    else
        echo "standards-refresh: build failed; keeping last good projections" >&2
    fi
fi

# Sync the wyattau-* skill copies OpenCode loads (never touch non-wyattau
# skills: those are owned by their own installers).
synced=0
for src in "$DIST"/skills/*/; do
    name="$(basename "$src")"
    dst="$SKILLS/wyattau-$name"
    if ! diff -qr "$src" "$dst" >/dev/null 2>&1; then
        rm -rf "$dst" && cp -r "$src" "$dst" && synced=$((synced + 1))
    fi
done
echo "standards-refresh: $synced skill copy(ies) refreshed"

date +%s > "$MARKER"
echo "standards-refresh: OK"
