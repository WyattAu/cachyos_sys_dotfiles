#!/usr/bin/env bash
# fleet-graph.sh - the fleet as data: hosts, network, storage, devices,
# containers and timers in one estate.data v1 envelope.
#
# Read-only and bounded (no sudo, no remote spawn). This is the queryable
# substrate that dashboards, docs and agents read instead of re-deriving
# fleet facts every session.
#
# Usage: fleet-graph.sh [--write]
#   --write   atomically replace $OUT instead of printing to stdout
# Env: OUT (default ~/.local/share/fleet/graph.json)
#
# NOTE: the host table is duplicated from host-diff.sh until fleet-hosts.tsv
# lands (ledger P0-3). Keep both in sync when a host moves.
set -u

OUT="${OUT:-$HOME/.local/share/fleet/graph.json}"
write=0
[ "${1:-}" = "--write" ] && write=1
f="$(mktemp -d)"
trap 'rm -rf "$f"' EXIT
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

# name|address|access|role
cat > "$f/hosts.tsv" <<'EOF'
workstation|192.168.0.105 / 192.168.1.1|local|dev machine, inter-zone router (wlan0 uplink, enp3s0 downstream)
services01|192.168.0.136|ssh -i ~/.config/opencode/keys/hosting01-deploy-ed25519 wyatt@192.168.0.136|ALL services: forgejo, traefik, keycloak, monitoring, ERPNext, ocis/ferro, matrix (/opt/stacks)
hosting01|192.168.0.120|ssh -i ~/.config/opencode/keys/hosting01-deploy-ed25519 root@192.168.0.120|R730 hypervisor, build offload (32t/39G/3.1T)
truenas|192.168.0.110|ssh -i ~/.ssh/id_ed25519_ferro_test truenas_admin@192.168.0.110|storage only: zfs, restic target, shares (UI :81/:444)
docker01|192.168.0.127|ssh -i ~/.config/opencode/keys/hosting01-deploy-ed25519 wyatt@192.168.0.127|tenant VM
docker02|192.168.0.129|ssh -i ~/.config/opencode/keys/hosting01-deploy-ed25519 wyatt@192.168.0.129|staging VM
m710q|192.168.1.191|ssh -i ~/.config/opencode/keys/hosting01-deploy-ed25519 wyatt@192.168.1.191|build board + CI runners
tradebot|192.168.0.113|ssh -i ~/.config/opencode/keys/hosting01-deploy-ed25519 wyatt@192.168.0.113|trading host
gpu-lab|192.168.0.131|ssh -i ~/.config/opencode/keys/hosting01-deploy-ed25519 wyatt@192.168.0.131|GPU experiments
EOF

# --- local facts -----------------------------------------------------------
{
    printf 'hostname=%s\n' "$(hostname)"
    printf 'kernel=%s\n' "$(uname -r)"
    printf 'arch=%s\n' "$(uname -m)"
    if . /etc/os-release 2>/dev/null; then printf 'os=%s\n' "${PRETTY_NAME:-${ID:-unknown}}"; fi
    printf 'uptime=%s\n' "$(uptime -p 2>/dev/null | sed 's/^up //')"
    printf 'cpu_model=%s\n' "$(lscpu | awk -F': +' '/^Model name/{print $2; exit}')"
    printf 'cpu_cores=%s\n' "$(nproc)"
    free -b | awk '/^Mem:/{printf "mem_total=%s\nmem_available=%s\n", $2, $7}
                 /^Swap:/{printf "swap_total=%s\nswap_used=%s\n", $2, $3}'
} > "$f/facts.txt" 2>/dev/null

findmnt -rno TARGET,SOURCE,FSTYPE,SIZE,AVAIL,USE%,OPTIONS -t btrfs,ext4,xfs,vfat,zfs \
    2>/dev/null | head -40 > "$f/mounts.tsv"
printf 'cmdline=%s\n' "$(cat /proc/cmdline)" >> "$f/facts.txt"
{
    printf 'firmware=%s\n' "$(systemd-analyze 2>/dev/null | sed -nE 's/^Startup finished in (.*)$/\1/p')"
    systemd-analyze blame 2>/dev/null | head -10
} > "$f/boot.txt"

ip -j addr show 2>/dev/null \
    | jq '[.[] | {ifname, operstate, mtu,
                  addresses: [.addr_info[]? | {family, local, prefixlen}]}]' \
    > "$f/ifaces.json"
ip -j route show default 2>/dev/null \
    | jq '[.[] | {dst, gateway, dev}]' > "$f/routes.json"
ip -j neigh 2>/dev/null \
    | jq '[.[] | {dst, dev, lladdr, state}] | sort_by(.dst) | .[:80]' \
    > "$f/neighbors.json"

timeout 10 docker network ls --format '{{json .}}' 2>/dev/null \
    | jq -s '[.[] | {name: .Name, driver: .Driver}] | sort_by(.name)' \
    > "$f/docker-networks.json"
timeout 10 docker ps -a --format '{{json .}}' 2>/dev/null \
    | jq -s '[.[] | {name: .Names, image: .Image, state: .State, status: .Status}]
             | sort_by(.name)' > "$f/docker-containers.json"

lsusb 2>/dev/null | sed -E 's/^Bus [0-9]+ Device [0-9]+: ID //' | head -40 \
    > "$f/usb.txt"
zramctl --output NAME,DISKS,SIZE,DATA,COMPR 2>/dev/null | head -5 \
    > "$f/zram.txt"
systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' \
    | head -40 > "$f/failed-system.txt"
systemctl --user --failed --no-legend --plain 2>/dev/null | awk '{print $1}' \
    | head -40 > "$f/failed-user.txt"
systemctl --user list-timers --no-legend --plain 2>/dev/null | awk '{print $NF}' \
    | sort -u | head -60 > "$f/timers.txt"
ss -lntuH 2>/dev/null | awk '{print $1, $5}' | sort -u | head -120 \
    > "$f/listeners.txt"

# --- assemble the envelope -------------------------------------------------
tmpout="$(mktemp)"
python3 - "$f" > "$tmpout" <<'PY'
import datetime, json, os, sys

tmp = sys.argv[1]

def lines(name, cap=500):
    try:
        with open(os.path.join(tmp, name)) as fh:
            return [ln.rstrip("\n") for ln in fh if ln.strip()][:cap]
    except FileNotFoundError:
        return []

def jload(name, default):
    try:
        with open(os.path.join(tmp, name)) as fh:
            return json.load(fh)
    except (FileNotFoundError, json.JSONDecodeError):
        return default

facts = {}
for line in lines("facts.txt"):
    if "=" in line:
        k, v = line.split("=", 1)
        facts[k] = v

hosts = []
for line in lines("hosts.tsv"):
    parts = (line.split("|") + ["", "", "", ""])[:4]
    hosts.append(dict(zip(("name", "address", "access", "role"), parts)))

storage = []
for line in lines("mounts.tsv"):
    cols = line.split()
    if len(cols) >= 7:
        storage.append(dict(zip(
            ("target", "source", "fstype", "size", "avail", "use", "options"),
            cols[:7])))

env = {
    "fmt": "estate.data",
    "ver": 1,
    "kind": "fleet.graph",
    "updated_at": datetime.datetime.now(datetime.timezone.utc)
                  .strftime("%Y-%m-%dT%H:%M:%SZ"),
    "data": {
        "hosts": hosts,
        "local": {
            "facts": facts,
            "storage": storage,
            "network": {
                "interfaces": jload("ifaces.json", []),
                "default_routes": jload("routes.json", []),
                "neighbors": jload("neighbors.json", []),
            },
            "docker": {
                "networks": jload("docker-networks.json", []),
                "containers": jload("docker-containers.json", []),
            },
            "usb": lines("usb.txt"),
            "zram": lines("zram.txt"),
            "boot": lines("boot.txt"),
            "systemd": {
                "failed_system": lines("failed-system.txt"),
                "failed_user": lines("failed-user.txt"),
                "user_timers": lines("timers.txt"),
            },
            "listeners": lines("listeners.txt"),
        },
        "sources": {
            "hosts": "fleet-graph.sh host table (dup of host-diff.sh until fleet-hosts.tsv)",
            "live": "local probes: iproute2, findmnt, docker, lsusb, zramctl, systemd, ss",
            "remote": "not probed here; host-diff.sh for the compatibility matrix",
        },
    },
}
print(json.dumps(env, sort_keys=True, indent=2))
PY

if [ "$write" -eq 1 ]; then
    dir="$(dirname "$OUT")"
    mkdir -p "$dir/history"
    mv "$tmpout" "$OUT"
    cp "$OUT" "$dir/history/$(date -u +%Y%m%dT%H%M%SZ).json"
    find "$dir/history" -name '*.json' -printf '%T@ %p\n' 2>/dev/null \
        | sort -rn | tail -n +49 | cut -d' ' -f2- | xargs -r rm -f
    echo "wrote $OUT (+ history snapshot)"
else
    cat "$tmpout"
    rm -f "$tmpout"
fi
