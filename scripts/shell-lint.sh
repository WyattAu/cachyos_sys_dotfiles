#!/bin/bash
# shell-lint - ratchet gate for shellcheck findings in scripts/.
#
# The tree has a pre-existing warning debt; a raw gate would be red from
# day one and get ignored. This compares findings against a checked-in
# baseline of `file SCcode` fingerprints and fails only on NEW ones.
# Fixing a finding without updating the baseline is fine (fewer is ok).
#
# Usage: shell-lint.sh [--update]
#   --update  rewrite .shellcheck-baseline from the current findings
set -u
cd "$(dirname "$0")" || exit 2
base=.shellcheck-baseline

shell_files() {
    for f in *; do
        [ -f "$f" ] || continue
        head -1 "$f" 2>/dev/null | grep -qE '^#!.*\b(bash|sh)\b' && echo "$f"
    done
}

current="$(mktemp)"
trap 'rm -f "$current"' EXIT
# shellcheck disable=SC2046  # word splitting is the point: one file per word
shellcheck -f gcc -S info $(shell_files) 2>/dev/null \
    | sed -nE 's/^([^:]+):[0-9]+:[0-9]+: .*\[(SC[0-9]+)\]$/\1 \2/p' \
    | sort -u > "$current"

if [ "${1:-}" = "--update" ]; then
    cp "$current" "$base"
    echo "shell-lint: baseline updated ($(wc -l < "$base") fingerprint(s))"
    exit 0
fi

[ -f "$base" ] || { echo "shell-lint: no $base; run --update first" >&2; exit 2; }
new="$(comm -13 "$base" "$current")"
if [ -n "$new" ]; then
    echo "shell-lint: NEW findings vs baseline:" >&2
    printf '%s\n' "$new" >&2
    exit 1
fi
echo "shell-lint: ok ($(wc -l < "$current") known finding(s), no new)"
