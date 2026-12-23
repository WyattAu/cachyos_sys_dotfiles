#!/usr/bin/env bash
# backup-coverage.sh — which catalog volumes the estate backup job covers.
#
# The catalog (estate/service-catalog.json) knows every volume mount on
# services01. The backup job (SimpleInfrastructureStack stacks/backup) backs
# up a fixed set of appdata subtrees plus the stack configs. This compares the
# two by first path component under the data root, so it works even when the
# same data is addressed as /opt/stacks here and /mnt/.../appdata in the job.
#
# Caveat: the backup JOB'S DEPLOYMENT is not verified here (no timer was found
# on services01), only the declared script. Exit 1 when anything is unbacked.
#
# Env: CATALOG, BACKUP_SH, DATA_BASE_ROOT
set -u

CATALOG="${CATALOG:-$HOME/.local/share/chezmoi/estate/service-catalog.json}"
BACKUP_SH="${BACKUP_SH:-$HOME/dev/src/github.com/WyattAu/SimpleInfrastructureStack/stacks/backup/scripts/backup.sh}"
DATA_BASE_ROOT="${DATA_BASE_ROOT:-/opt/stacks}"

[ -r "$CATALOG" ] || { echo "no catalog at $CATALOG (run service-catalog.sh --write)" >&2; exit 2; }
[ -r "$BACKUP_SH" ] || { echo "no backup script at $BACKUP_SH" >&2; exit 2; }

# Backed stack subtrees, from the job's own "$DATA_BASE/<x>" arguments.
# shellcheck disable=SC2016  # single quotes deliberate: match the literal $DATA_BASE
backed=$(grep -oE '\$DATA_BASE/[a-z0-9_-]+' "$BACKUP_SH" | sed 's|\$DATA_BASE/||' | sort -u | tr '\n' ' ')
echo "data root: $DATA_BASE_ROOT"
echo "backed subtrees (from $(basename "$BACKUP_SH")): $backed"

# shellcheck disable=SC2086  # word splitting deliberate: one arg per subtree
python3 - "$CATALOG" "$DATA_BASE_ROOT" $backed <<'PY'
import json, sys
catalog, data_root = sys.argv[1], sys.argv[2]
backed = set(sys.argv[3:])
d = json.load(open(catalog))
services = d["data"]["services"]

covered, unbacked, named, relative, unresolved = {}, {}, {}, {}, {}
for s in services:
    for v in s.get("volumes", []):
        src = v.split(":")[0].replace("${DATA_BASE_PATH}", data_root)
        stack = s["stack"]
        if src.startswith(data_root):
            first = src[len(data_root):].lstrip("/").split("/")[0]
            (covered if first in backed else unbacked).setdefault(stack, set()).add(src)
        elif src.startswith("/"):
            covered.setdefault(stack, set()).add(src)  # outside appdata, host path
        elif src.startswith("."):
            relative.setdefault(stack, set()).add(src)
        elif "$" in src:
            unresolved.setdefault(stack, set()).add(src)
        else:
            named.setdefault(stack, set()).add(src)

def block(title, mapping, limit=8):
    total = sum(len(v) for v in mapping.values())
    print(f"\n{title}: {total} across {len(mapping)} stacks")
    for stack, paths in sorted(mapping.items())[:limit]:
        print(f"  {stack}: {', '.join(sorted(paths))[:140]}")

block("covered", covered)
block("UNBACKED (under data root, outside every backed subtree)", unbacked)
block("named docker volumes (not path-backed)", named)
block("relative binds", relative)
block("unresolved ${VAR} sources", unresolved)
seen = set()
for s in services:
    for v in s.get("volumes", []):
        src = v.split(":")[0].replace("${DATA_BASE_PATH}", data_root)
        if src.startswith(data_root):
            seen.add(src[len(data_root):].lstrip("/").split("/")[0])
missing_backed = sorted(backed - seen)
if missing_backed:
    print(f"\nbacked subtrees with no catalog match (dead backup paths?): {', '.join(missing_backed)}")
print()
sys.exit(1 if unbacked else 0)
PY
