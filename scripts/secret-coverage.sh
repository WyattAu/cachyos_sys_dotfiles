#!/usr/bin/env bash
# secret-coverage.sh — every ${VAR} a stack references must come from somewhere.
#
# Scans compose files on a remote host for ${VAR} references, collects the keys
# defined in each stack's .env (NAMES ONLY, never values), and reports:
#   - referenced but undefined  (a service will start with an empty secret)
#   - defined but unreferenced  (dead secret, rotation burden with no consumer)
#   - defined in a different stack's .env than the one referencing it
#
# Usage: secret-coverage.sh [--check]   (--check exits 1 on missing vars)
# Env:   REMOTE_HOST, REMOTE_KEY, REMOTE_PREFIX, STACKS_DIR
set -u

REMOTE_HOST="${REMOTE_HOST:-wyatt@192.168.0.136}"
REMOTE_KEY="${REMOTE_KEY:-$HOME/.config/opencode/keys/hosting01-deploy-ed25519}"
REMOTE_PREFIX="${REMOTE_PREFIX:-}"
STACKS_DIR="${STACKS_DIR:-/opt/stacks}"

mode=report
[ "${1:-}" = "--check" ] && mode=check

ssh -i "$REMOTE_KEY" -o BatchMode=yes -o ConnectTimeout=10 \
    "$REMOTE_HOST" "${REMOTE_PREFIX}python3 - '$STACKS_DIR'" <<'PY'
import os, re, sys

root = sys.argv[1]
global_env_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "global.env")
define_re = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=")
ref_re = re.compile(r"\$\{([A-Za-z_][A-Za-z0-9_]*)")

global_keys = set()
if os.path.isfile(global_env_path):
    try:
        for line in open(global_env_path, encoding="utf-8", errors="replace"):
            m = define_re.match(line)
            if m:
                global_keys.add(m.group(1))
    except OSError:
        pass
print(f"global env: {global_env_path} ({len(global_keys)} keys)")

env = {}          # stack -> set(keys)
refs = {}         # stack -> set(keys)
for stack in sorted(os.listdir(root)):
    d = os.path.join(root, stack)
    if not os.path.isdir(d):
        continue
    try:
        names = sorted(os.listdir(d))
    except OSError:
        print(f"unreadable stack (skipped): {stack}", file=sys.stderr)
        continue
    for name in names:
        p = os.path.join(d, name)
        if name == ".env" and os.path.isfile(p):
            try:
                for line in open(p, encoding="utf-8", errors="replace"):
                    m = define_re.match(line)
                    if m:
                        env.setdefault(stack, set()).add(m.group(1))
            except OSError:
                pass
        elif re.match(r"^(docker-)?compose(\.ya?ml)?$", name) and os.path.isfile(p):
            try:
                text = open(p, encoding="utf-8", errors="replace").read()
            except OSError:
                continue
            refs.setdefault(stack, set()).update(ref_re.findall(text))

missing_total = 0
print("stack | refs | defined | missing")
for stack in sorted(set(refs) | set(env)):
    r, e = refs.get(stack, set()), env.get(stack, set()) | global_keys
    missing = sorted(r - e)
    elsewhere = sorted(
        k for k in missing for s2, e2 in env.items() if s2 != stack and k in e2)
    missing_total += len(missing)
    flag = ""
    if missing:
        flag = "  MISSING: " + ",".join(missing)
        if elsewhere:
            flag += "  (defined in another stack: " + ",".join(sorted(set(elsewhere))) + ")"
    print(f"{stack} | {len(r)} | {len(e)} | {len(missing)}{flag}")

for stack in sorted(env):
    unused = sorted(env[stack] - refs.get(stack, set()))
    if unused:
        print(f"unused-secret {stack}: {','.join(unused)}")

print(f"\ntotal missing references: {missing_total}")
sys.exit(1 if missing_total else 0)
PY
rc=$?
if [ "$mode" = check ]; then
    exit "$rc"
fi
exit 0
