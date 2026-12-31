#!/bin/bash
# offload-build.sh - run a repo build/test on hosting01 (R730, 32 threads, 39G RAM).
# usage: offload-build.sh <local-repo-path> [command...]
#   default command: cargo build --release
# Flow: push current branch -> sync on hosting01 (/root/src/<name>) -> run detached
#       there -> watch with the printed tail command. Never blocks this workstation.
# Memory admission control (round item 12): before dispatching, probes hosting01
#   `free -m`; refuses (exit 2) when MemAvailable < 8192 MB or SwapUsed > 20%
#   (hosting01 also hosts PVE VMs - docker01 tenant-prod shares the R730).
#   Bypass: append --force anywhere in the args, or export OFFLOAD_ADMIT=0.
#   An unreachable hosting01 fails OPEN for the probe (warns, continues) -
#   the dispatch itself will fail anyway if the host is truly down.
set -euo pipefail
K=~/.config/opencode/keys/hosting01-deploy-ed25519
H=root@192.168.0.120
SSH="ssh -i $K -o ConnectTimeout=10 $H"

# sccache when available locally and on hosting01 (compile cache shared
# across offloaded builds; round-13 item 45). Absent = plain builds.
if command -v sccache >/dev/null 2>&1; then
    export RUSTC_WRAPPER=sccache
    export SCCACHE_DIR="$HOME/.cache/sccache"
fi

repo=${1:?usage: offload-build.sh <local-repo> [command...]}
shift || true
cmd=${*:-cargo build --release}

# -- admission control: fail-closed on measured memory pressure, fail-open
# -- on probe failure. Bypass: --force arg or OFFLOAD_ADMIT=0 (see header).
force=false
for a in "$@"; do [ "$a" = "--force" ] && force=true; done
if [ "${OFFLOAD_ADMIT:-1}" = "0" ] || [ "$force" = true ]; then
    echo "admission control bypassed (--force / OFFLOAD_ADMIT=0)"
else
    FREE_OUT=$($SSH "free -m" 2>/dev/null || true)
    if [ -n "$FREE_OUT" ]; then
        AVAIL=$(awk '/MemAvailable/ {print $2}' <<<"$FREE_OUT")
        read -r SW_TOTAL SW_USED <<< "$(awk '/^Swap:/ {print $2, $3}' <<<"$FREE_OUT")"
        SW_PCT=0
        [ -n "${SW_TOTAL:-0}" ] && [ "$SW_TOTAL" -gt 0 ] && SW_PCT=$(( SW_USED * 100 / SW_TOTAL ))
        if [ -n "$AVAIL" ] && { [ "$AVAIL" -lt 8192 ] || [ "$SW_PCT" -gt 20 ]; }; then
            echo "memory admission control: hosting01 under pressure (MemAvailable=${AVAIL}MB, SwapUsed=${SW_PCT}%)"
            echo "bypass with: offload-build.sh <repo> --force [command...] or OFFLOAD_ADMIT=0"
            exit 2
        fi
    else
        echo "note: hosting01 admission probe failed (unreachable?) - continuing"
    fi
fi

cd "$repo"
toplevel=$(git rev-parse --show-toplevel)
name=$(basename "$toplevel")
branch=$(git branch --show-current)
[ -n "$branch" ] || { echo "detached HEAD - commit to a branch first"; exit 1; }
dirty=$(git status --porcelain | wc -l)
[ "$dirty" -eq 0 ] || echo "note: $dirty uncommitted files stay LOCAL (commit for full fidelity)"
expected_head=$(git rev-parse "$branch")
git push -q origin "$branch" || { echo "OFFLOAD ABORT: push failed"; exit 1; }
current_head=$(git rev-parse "$branch")
if [ "$current_head" != "$expected_head" ]; then
    echo "OFFLOAD ABORT: branch $branch moved during the pre-push gate"
    echo "(expected $expected_head, now $current_head) - the remote may now"
    echo "hold a stale ref; re-run the offload from the current HEAD."
    exit 1
fi

$SSH "mkdir -p /root/src/$name"
if $SSH "test -d /root/src/$name/.git"; then
  $SSH "cd /root/src/$name && git fetch -q origin $branch && git checkout -q -B $branch origin/$branch"
else
  url=$(git remote get-url origin)
  $SSH "git clone -q -b $branch $url /root/src/$name"
fi

echo "offloading [$name@$branch]: $cmd"
# optional completion ping: export NTFY_TOPIC=<topic url> and the remote log
# ends with a push when the build finishes (the EXIT=n convention).
if [ -n "${NTFY_TOPIC:-}" ]; then
  cmd="$cmd; rc=\$?; echo EXIT=\$rc; curl -sf -m 10 -d \"offload $name@$branch finished EXIT=\$rc\" '$NTFY_TOPIC' > /dev/null || true"
fi
printf '%s\n' "$cmd" | $SSH "cd /root/src/$name && cat > offload-cmd.sh"
$SSH "cd /root/src/$name && setsid nohup bash offload-cmd.sh > offload.log 2>&1 < /dev/null & echo started"
echo "progress: ssh -i $K $H tail -f /root/src/$name/offload.log"
echo "artifacts: scp -i $K $H:/root/src/$name/<path> ."
