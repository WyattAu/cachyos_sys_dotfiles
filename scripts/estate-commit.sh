#!/usr/bin/env bash
# estate-commit - commit only the paths you name (multi-session safety).
#
# The dev tree is shared by concurrent sessions: a plain `git commit`
# sweeps whatever another session has staged, and `git add -A` claims
# work you did not do. This helper stages exactly the named paths,
# prints the full staged set, and refuses when the index holds
# anything outside that set.
#
# Usage:
#   estate-commit -m "<message>" -- <path> [<path>...]
#     [--repo <dir>] [--allow-prestaged] [--no-verify] [--push]
#
# Exit codes: 0 committed, 2 refused (foreign staged paths), 1 error.
set -euo pipefail

repo="."
msg=""
allow_prestaged=0
no_verify=0
push=0
paths=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -m) msg="${2:-}"; shift 2 ;;
        --repo) repo="${2:-}"; shift 2 ;;
        --allow-prestaged) allow_prestaged=1; shift ;;
        --no-verify) no_verify=1; shift ;;
        --push) push=1; shift ;;
        --) shift; paths=("$@"); break ;;
        *) echo "estate-commit: unknown argument: $1" >&2; exit 1 ;;
    esac
done

[[ -n "$msg" ]] || { echo "estate-commit: -m <message> is required" >&2; exit 1; }
[[ ${#paths[@]} -gt 0 ]] || { echo "estate-commit: name the paths to commit after --" >&2; exit 1; }
cd "$repo"

# 1. Stage exactly the named paths (tracked-or-untracked, dirs expanded).
git add -- "${paths[@]}"

# 2. Compute: staged set minus named set = foreign.
declare -A named=()
for p in "${paths[@]}"; do
    named["${p%/}"]=1
done
foreign=()
while IFS= read -r f; do
    ok=0
    for n in "${!named[@]}"; do
        [[ "$f" == "$n" || "$f" == "$n"/* ]] && { ok=1; break; }
    done
    [[ $ok -eq 0 ]] && foreign+=("$f")
done < <(git diff --cached --name-only)

# 3. Print the staged set for review (always, even when clean).
echo "== staged for: $msg"
git diff --cached --stat | tail -n +1

if [[ ${#foreign[@]} -gt 0 ]]; then
    if [[ $allow_prestaged -eq 1 ]]; then
        echo "== WARNING: committing foreign pre-staged paths (--allow-prestaged):" >&2
        printf '   %s\n' "${foreign[@]}" >&2
    else
        echo "== REFUSING: the index holds paths you did not name:" >&2
        printf '   %s\n' "${foreign[@]}" >&2
        echo "   (another session staged them - unstage with: git restore --staged <path>," >&2
        echo "    or commit everything deliberately with --allow-prestaged)" >&2
        exit 2
    fi
fi

# 4. Commit (and optionally push).
if [[ $no_verify -eq 1 ]]; then
    git commit --quiet --no-verify -m "$msg"
else
    git commit --quiet -m "$msg"
fi
[[ $push -eq 1 ]] && git push --quiet
git log --oneline -1
