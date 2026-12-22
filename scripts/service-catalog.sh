#!/usr/bin/env bash
# service-catalog.sh — inventory every compose service deployed on the NAS.
#
# Reads each stack's compose file over SSH (sudo -n) and emits an
# estate.data v1 envelope on stdout, or writes it to $OUT with --write.
# Deterministic: services are sorted, JSON keys are sorted, no timestamps
# except updated_at.
#
# Usage: service-catalog.sh [--write]
# Env:   NAS_HOST, NAS_KEY, STACKS_DIR, OUT
set -u

NAS_HOST="${NAS_HOST:-truenas_admin@192.168.0.110}"
NAS_KEY="${NAS_KEY:-$HOME/.ssh/id_ed25519_ferro_test}"
STACKS_DIR="${STACKS_DIR:-/mnt/pool_HDD_x2/infra/stacks/stacks}"
OUT="${OUT:-$HOME/.local/share/chezmoi/estate/service-catalog.json}"

services=$(ssh -i "$NAS_KEY" -o BatchMode=yes -o ConnectTimeout=10 \
    "$NAS_HOST" "sudo -n python3 - '$STACKS_DIR'" <<'PY'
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
        cur = None
        for line in lines:
            if re.match(r"^services:\s*$", line):
                in_services, in_ports, cur = True, False, None
                continue
            if in_services and re.match(r"^[A-Za-z]", line):
                in_services, in_ports, cur = False, False, None
                continue
            if not in_services:
                continue
            m = re.match(r"^  ([A-Za-z0-9_.-]+):\s*$", line)
            if m:
                cur = {"stack": stack, "service": m.group(1), "image": "", "ports": []}
                out.append(cur)
                in_ports = False
                continue
            if cur is None:
                continue
            if re.match(r"^    ports:\s*$", line):
                in_ports = True
                continue
            if re.match(r"^    [A-Za-z0-9_.-]+:", line):
                in_ports = False
            m = re.match(r"^    image:\s*(\S+)", line)
            if m:
                cur["image"] = m.group(1)
            m = re.match(r"^    container_name:\s*(\S+)", line)
            if m:
                cur["container_name"] = m.group(1)
            m = re.match(r'^    - "?([0-9]+:[0-9]+)"?\s*$', line)
            if m and in_ports:
                cur["ports"].append(m.group(1))
print(json.dumps(out, sort_keys=True))
PY
) || { echo "service-catalog: NAS unreachable" >&2; exit 2; }

printf '%s' "$services" | python3 -c '
import datetime, json, sys
services = json.load(sys.stdin)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
env = {
    "fmt": "estate.data",
    "ver": 1,
    "kind": "estate.service-catalog",
    "updated_at": stamp,
    "data": {"host": "truenas", "stack_root": sys.argv[1], "services": services},
}
print(json.dumps(env, sort_keys=True, indent=2))
' "$STACKS_DIR" > "/tmp/service-catalog.$$.json" || { rm -f "/tmp/service-catalog.$$.json"; exit 1; }

if [ "${1:-}" = "--write" ]; then
    mkdir -p "$(dirname "$OUT")"
    mv "/tmp/service-catalog.$$.json" "$OUT"
    echo "wrote $OUT"
else
    cat "/tmp/service-catalog.$$.json"
    rm -f "/tmp/service-catalog.$$.json"
fi
