#!/bin/bash
# pin-train - weekly cooldown-due pin dispatcher (EP-8: opens PRs, never merges).
# Reads estate-audit drift findings (offline cache), applies the OMNI-CORE 11d
# cooldown calendar (majors 30d / minors 7d / patches 3d), opens ONE PR on
# WyattAu/estate-integration with all due bumps. PIN_TRAIN_DRY=1 computes and
# logs without touching the repo.
set -uo pipefail
ENG="$HOME/dev/src/github.com/WyattAu/engineering-standards"
REPO="WyattAu/estate-integration"
LOG="$HOME/.local/state/estate-registries/pin-train.log"
mkdir -p "$(dirname "$LOG")"

if [[ ! -d "$ENG" ]] || ! command -v gh >/dev/null 2>&1; then
    echo "$(date -Is) skip: eng repo or gh missing on this host" >> "$LOG"
    exit 0
fi

DUE_JSON="$(mktemp)"
python3 - "$ENG" > "$DUE_JSON" <<'PY'
import json, re, subprocess, sys, datetime as dt
eng = sys.argv[1]
raw = subprocess.run(["python3", eng + "/scripts/estate-audit.py", "--offline", "--json"],
                     capture_output=True, text=True)
try:
    d = json.loads(raw.stdout)
except json.JSONDecodeError:
    print("[]"); raise SystemExit(0)
today = dt.date.today()
due = []
for f in d.get("findings", []):
    if f.get("kind") != "drift":
        continue
    m = re.search(r"pins =(\S+) but crates\.io has (\S+) \(published (\d{4}-\d{2}-\d{2})\)",
                  f.get("message", ""))
    if not m:
        continue
    old, new, pub = m.groups()
    o, n = [int(x) for x in old.split(".")], [int(x) for x in new.split(".")]
    if n[0] > o[0]:
        age = 30          # major
    elif n[1] > o[1]:
        age = 7           # minor (0.x minors included: they break, hence review, not speed)
    else:
        age = 3           # patch
    if today >= dt.date.fromisoformat(pub) + dt.timedelta(days=age):
        due.append({"crate": f["subject"], "old": old, "new": new})
print(json.dumps(due))
PY

mapfile -t DUE < <(python3 -c "
import json,sys
for b in json.load(open('$DUE_JSON')): print(b['crate'], b['old'], b['new'])")

if [[ ${#DUE[@]} -eq 0 ]]; then
    echo "$(date -Is) nothing due" >> "$LOG"
    exit 0
fi
if [[ "${PIN_TRAIN_DRY:-0}" == "1" ]]; then
    echo "$(date -Is) DRY due: ${DUE[*]}" >> "$LOG"
    printf 'due: %s\n' "${DUE[*]}"
    exit 0
fi

# One PR per run; never stack on an open pin-train PR.
if gh pr list --repo "$REPO" --state open --search "pin-train in:title" --limit 1 | grep -q .; then
    echo "$(date -Is) skip: open pin-train PR already awaiting CI" >> "$LOG"
    exit 0
fi

WORK="$(mktemp -d)/estate-integration"
git clone --quiet --depth 1 "https://github.com/$REPO.git" "$WORK"
BR="pin-train/$(date +%Y-%m-%d)"
git -C "$WORK" checkout -qb "$BR"

CRATES=()
for entry in "${DUE[@]}"; do
    read -r crate old new <<< "$entry"
    old_line="${crate} = \"=${old}\""
    new_line="${crate} = \"=${new}\""
    # Verify the old pin exists before substituting (stale-cache entries
    # point at pins already bumped elsewhere - skip, don't miscount).
    if grep -qF "$old_line" "$WORK/Cargo.toml" \
       && sed -i "s|^${crate} = \"=${old}\"|${crate} = \"=${new}\"|" "$WORK/Cargo.toml" \
       && grep -qF "$new_line" "$WORK/Cargo.toml"; then
        CRATES+=("${crate}=${new}")
    fi
done
if [[ ${#CRATES[@]} -eq 0 ]]; then
    echo "$(date -Is) no pins matched Cargo.toml patterns" >> "$LOG"
    exit 0
fi
( cd "$WORK" && for c in "${CRATES[@]}"; do
    name="${c%%=*}"; ver="${c##*=}"
    cargo update -p "$name" --precise "$ver" >/dev/null 2>&1 || true
done )

git -C "$WORK" add -A
git -C "$WORK" commit -qm "pin-train: cooldown-due bumps (${CRATES[*]})

Due per OMNI-CORE 11d cooldown calendar; opened by pin-train dispatcher.
estate-audit drift findings; EP-8: this PR proposes, review extracts."
git -C "$WORK" push -q "https://github.com/$REPO.git" "$BR"
gh pr create --repo "$REPO" --head "$BR" \
    --title "pin-train: ${#CRATES[@]} cooldown-due pin bump(s)" \
    --body "Due per OMNI-CORE 11d: ${CRATES[*]}. CI gates; merge extracts (EP-8)." \
    >/dev/null 2>&1
echo "$(date -Is) PR opened: ${CRATES[*]}" >> "$LOG"
echo "pin-train: PR opened for ${CRATES[*]}"
