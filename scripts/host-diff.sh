#!/usr/bin/env bash
# host-diff.sh — one bounded probe per host, printed as a matrix.
#
# The compatibility surface of the fleet in one table: kernel, distro, CPU
# count, memory, root free space, docker/rust versions, Nix presence.
# Outliers jump out (a host on another kernel or without docker). No sudo,
# read-only, 8s timeout per host; an unreachable host reports "-".
#
# Usage: host-diff.sh [host ...]   (default: every host below)
# Env:   HOSTS_TIMEOUT
set -u

TIMEOUT="${HOSTS_TIMEOUT:-8}"
HOSTING_KEY="$HOME/.config/opencode/keys/hosting01-deploy-ed25519"

# name|ssh-target|key   (empty target = this machine)
HOSTS=(
    "workstation||"
    "services01|wyatt@192.168.0.136|$HOSTING_KEY"
    "hosting01|root@192.168.0.120|$HOSTING_KEY"
    "docker01|wyatt@192.168.0.127|$HOSTING_KEY"
    "docker02|wyatt@192.168.0.129|$HOSTING_KEY"
    "m710q|wyatt@192.168.1.191|$HOSTING_KEY"
    "tradebot|wyatt@192.168.0.113|$HOSTING_KEY"
    "gpu-lab|wyatt@192.168.0.131|$HOSTING_KEY"
    "truenas|truenas_admin@192.168.0.110|$HOME/.ssh/id_ed25519_ferro_test"
)

PROBE='uname -r; (. /etc/os-release 2>/dev/null && echo $ID) || echo -; nproc; awk "/MemTotal/{printf \"%.0f\n\", \$2/1048576}" /proc/meminfo; df -BG --output=avail / | tail -1 | awk "{print \$1+0}"; d=$(docker --version 2>/dev/null | cut -d" " -f3 | tr -d ","); echo "${d:--}"; r=$(rustc --version 2>/dev/null | cut -d" " -f2); echo "${r:--}"; command -v nix >/dev/null && echo nix || echo -; systemctl is-active docker 2>/dev/null || echo -'

probe() {  # target key -> "kernel distro cpus mem rootfree docker rust nix dockerstate"
    local target=$1 key=$2
    if [ -z "$target" ]; then
        timeout "$TIMEOUT" bash -c "$PROBE" 2>/dev/null
    else
        timeout "$TIMEOUT" ssh -i "$key" -o BatchMode=yes -o ConnectTimeout=5 \
            "$target" "$PROBE" 2>/dev/null
    fi
}

want="$*"
fmt='%s | %s | %s | %s | %s | %s | %s | %s | %s | %s\n'
printf "$fmt" host kernel distro cpus memGB rootGB docker rust nix dock
for entry in "${HOSTS[@]}"; do
    name=${entry%%|*}
    rest=${entry#*|}
    target=${rest%%|*}
    key=${rest#*|}
    if [ -n "$want" ] && ! printf '%s\n' $want | grep -qx "$name"; then
        continue
    fi
    out=$(probe "$target" "$key")
    if [ -z "$out" ]; then
        printf "$fmt" "$name" unreachable - - - - - - - -
        continue
    fi
    mapfile -t f <<< "$out"
    printf "$fmt" \
        "$name" "${f[0]:--}" "${f[1]:--}" "${f[2]:--}" "${f[3]:--}" \
        "${f[4]:--}" "${f[5]:--}" "${f[6]:--}" "${f[7]:--}" "${f[8]:--}"
done
