#!/bin/bash
# estate-pipeline-scan — daily demand-pipeline scan: refresh intel digests,
# run the need-radar pipeline, commit outputs locally.
#
# Companion to the monetization pipeline
# (need-radar/notes/monetization-pipeline/DESIGN.md). The timer NEVER pushes:
# pushes go through the repo-lease gate and stay session-owned. Sessions and
# the operator push need-radar at their own cadence.
#
# Log: ~/.local/share/fleet/pipeline-scan/YYYY-MM-DD.log (last 14 kept)

set -u

LOG_DIR="$HOME/.local/share/fleet/pipeline-scan"
mkdir -p "$LOG_DIR"
TODAY="$(date +%F)"
LOG="$LOG_DIR/$TODAY.log"
LOCK="/tmp/estate-pipeline-scan.lock"

# One scan at a time (timer + manual overlap).
exec 9>"$LOCK"
flock -n 9 || exit 0

RADAR="$HOME/dev/src/github.com/WyattAu/need-radar"
if [ ! -d "$RADAR" ]; then
    echo "$(date -Is) need-radar tree missing on this host; skipping" >> "$LOG"
    exit 0
fi

export CARGO_TARGET_DIR="$HOME/.cache/cargo-target"
cd "$RADAR" || exit 1

echo "$(date -Is) intel: refreshing digests" >> "$LOG"
make intel >> "$LOG" 2>&1

# problem-miner digests land BEFORE the radar run so the run sees them
# (need-radar intel_globs points at problem-miner/intel/*.md). Daily, cap 40.
MINER="$HOME/dev/src/github.com/WyattAu/problem-miner"
if [ -d "$MINER" ]; then
    cd "$MINER" || exit 1
    echo "$(date -Is) miner: run cap 40" >> "$LOG"
    cargo run -q -p problem-miner -- run --cap 40 >> "$LOG" 2>&1
    git add intel >> "$LOG" 2>&1
    if ! git diff --cached --quiet; then
        git commit -q -m "chore: miner digests $TODAY" >> "$LOG" 2>&1 \
            && echo "$(date -Is) miner digests committed" >> "$LOG"
    fi
    cd "$RADAR" || exit 1
fi

# Weekly what-paid: Mondays only (revenue digests feed the radar run below).
# DB URL via key file (0600, estate-keys pattern); dormant until it exists.
PAYKIT="$HOME/dev/src/github.com/WyattAu/pay-kit"
if [ "$(date +%u)" = "1" ] && [ -f "$HOME/.config/opencode/keys/ledger-db-url" ] && [ -d "$PAYKIT" ]; then
    cd "$PAYKIT" || exit 1
    echo "$(date -Is) what-paid: weekly report" >> "$LOG"
    DATABASE_URL="$(cat "$HOME/.config/opencode/keys/ledger-db-url")" \
        cargo run -q -p what-paid >> "$LOG" 2>&1 \
        || echo "$(date -Is) what-paid: failed (db unreachable?)" >> "$LOG"
    git add intel >> "$LOG" 2>&1
    if ! git diff --cached --quiet; then
        git commit -q -m "chore: what-paid digests $TODAY" >> "$LOG" 2>&1 \
            && echo "$(date -Is) what-paid digests committed" >> "$LOG"
    fi
    cd "$RADAR" || exit 1
fi

echo "$(date -Is) radar: run" >> "$LOG"
cargo run -q -p need-radar -- run >> "$LOG" 2>&1

git add intel reports >> "$LOG" 2>&1
if git diff --cached --quiet; then
    echo "$(date -Is) no report changes" >> "$LOG"
else
    if git commit -q -m "chore: pipeline scan reports $TODAY" >> "$LOG" 2>&1; then
        echo "$(date -Is) committed locally" >> "$LOG"
    else
        echo "$(date -Is) commit failed (see above)" >> "$LOG"
    fi
fi

# Publish the public demand feed to the x402-gate (live since 2026-12-27).
# Failure must never fail the scan: a down gate is a feed problem, not a
# mining problem.
if [[ -f "$RADAR/state/public-feed.json" ]]; then
    if "$HOME/dev/src/github.com/WyattAu/x402-gate/deploy/publish-feed.sh" >> "$LOG" 2>&1; then
        echo "$(date -Is) feed published to x402-gate" >> "$LOG"
    else
        echo "$(date -Is) feed publish failed (gate down? non-fatal)" >> "$LOG"
    fi
fi

# Bounded log window.
ls -1t "$LOG_DIR"/*.log 2>/dev/null | tail -n +15 | xargs -r rm -f
