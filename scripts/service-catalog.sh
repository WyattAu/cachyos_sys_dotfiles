#!/usr/bin/env bash
# service-catalog.sh - inventory every compose service deployed on the NAS.
#
# Reads each stack's compose file (over SSH on the NAS, or from a local
# directory for testing) and emits an estate.data v1 envelope on stdout, or
# writes it to $OUT with --write.
#
# Usage: service-catalog.sh [--local] [--write]
#   --local   parse $STACKS_DIR on this machine instead of a remote host
# Env: REMOTE_HOST, REMOTE_KEY, REMOTE_PREFIX (e.g. "sudo -n "), REMOTE_LABEL,
#      STACKS_DIR, OUT
set -u

REMOTE_HOST="${REMOTE_HOST:-truenas_admin@192.168.0.110}"
REMOTE_KEY="${REMOTE_KEY:-$HOME/.ssh/id_ed25519_ferro_test}"
REMOTE_PREFIX="${REMOTE_PREFIX:-sudo -n }"
REMOTE_LABEL="${REMOTE_LABEL:-truenas}"
STACKS_DIR="${STACKS_DIR:-/mnt/pool_HDD_x2/infra/stacks/stacks}"
OUT="${OUT:-$HOME/.local/share/chezmoi/estate/service-catalog.json}"

mode=nas
write=0
for arg in "$@"; do
    case "$arg" in
        --local) mode=local ;;
        --write) write=1 ;;
        *) echo "usage: service-catalog.sh [--local] [--write]" >&2; exit 64 ;;
    esac
done

# One parser, two execution contexts: run it locally, or feed it to the NAS
# over ssh (`sudo -n python3 -`) so the estate has a single implementation.
prog=$(mktemp)
trap 'rm -f "$prog"' EXIT
cat > "$prog" <<'PY'
import json, os, re, sys

root = sys.argv[1]
out = []
for stack in sorted(os.listdir(root)):
    d = os.path.join(root, stack)
    if not os.path.isdir(d):
        continue
    for name in sorted(os.listdir(d)):
        if not re.match(r"^(docker-)?compose(\.ya?ml)?$", name):
            continue
        try:
            lines = open(os.path.join(d, name), encoding="utf-8", errors="replace").read().splitlines()
        except OSError:
            continue
        in_services = False
        in_ports = False
        in_volumes = False
        cur = None
        for line in lines:
            if re.match(r"^services:\s*$", line):
                in_services, in_ports, in_volumes, cur = True, False, False, None
                continue
            if in_services and re.match(r"^[A-Za-z]", line):
                in_services, in_ports, in_volumes, cur = False, False, False, None
                continue
            if not in_services:
                continue
            m = re.match(r"^  ([A-Za-z0-9_.-]+):\s*$", line)
            if m:
                cur = {"stack": stack, "service": m.group(1), "image": "", "ports": [],
                       "volumes": [], "env_files": []}
                out.append(cur)
                in_ports = in_volumes = False
                continue
            if cur is None:
                continue
            if re.match(r"^    ports:\s*$", line):
                in_ports, in_volumes = True, False
                continue
            if re.match(r"^    volumes:\s*$", line):
                in_volumes, in_ports = True, False
                continue
            if re.match(r"^    [A-Za-z0-9_.-]+:", line):
                in_ports = in_volumes = False
            m = re.match(r"^    image:\s*(\S+)", line)
            if m:
                cur["image"] = m.group(1)
            m = re.match(r"^    container_name:\s*(\S+)", line)
            if m:
                cur["container_name"] = m.group(1)
            m = re.match(r'^    - "?([0-9]+:[0-9]+)"?\s*$', line)
            if m and in_ports:
                cur["ports"].append(m.group(1))
            m = re.match(r"^    - (\S.*)$", line)
            if m and in_volumes:
                cur["volumes"].append(m.group(1).strip().strip("\"'"))
            if re.match(r"^    env_file:", line):
                rest = line.split(":", 1)[1].strip()
                if rest:
                    cur["env_files"].append(rest.strip("\"'"))
                else:
                    cur["env_files"].append("[list]")
print(json.dumps(out, sort_keys=True))
PY

if [ "$mode" = local ]; then
    services=$(python3 "$prog" "$STACKS_DIR") || { echo "service-catalog: parse failed" >&2; exit 1; }
    catalog_host=local
else
    services=$(ssh -i "$REMOTE_KEY" -o BatchMode=yes -o ConnectTimeout=10 \
        "$REMOTE_HOST" "${REMOTE_PREFIX}python3 - '$STACKS_DIR'" < "$prog") \
        || { echo "service-catalog: remote host unreachable" >&2; exit 2; }
    catalog_host="$REMOTE_LABEL"
fi

tmp="$(mktemp)"
printf '%s' "$services" | python3 -c '
import datetime, json, sys
services = json.load(sys.stdin)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
env = {
    "fmt": "estate.data",
    "ver": 1,
    "kind": "estate.service-catalog",
    "updated_at": stamp,
    "generated_by": "scripts/service-catalog.sh (chezmoi dotfiles)",
    "data": {"host": sys.argv[2], "stack_root": sys.argv[1], "services": services},
}
print(json.dumps(env, sort_keys=True, indent=2))
' "$STACKS_DIR" "$catalog_host" > "$tmp" || { rm -f "$tmp"; exit 1; }

if [ "$write" -eq 1 ]; then
    mkdir -p "$(dirname "$OUT")"
    mv "$tmp" "$OUT"
    echo "wrote $OUT"
else
    cat "$tmp"
    rm -f "$tmp"
fi
