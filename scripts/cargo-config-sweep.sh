#!/bin/bash
# cargo-config-sweep - classify absolute target-dir paths under the dev tree.
#
# sys-check flags every working-tree hit of `target-dir = "/..."`. One
# count hides three different repairs:
#   committed  HEAD itself carries the path -> needs a repo commit
#   local      tracked file, HEAD clean      -> cargo-config-janitor.sh reverts
#   untracked  not in git                  -> delete by hand
#
# Usage: cargo-config-sweep.sh [--apply] [--prune] [--limit N]
#   --apply   for committed offenders only: drop the target-dir line and
#             commit locally. Never pushes: pushes pass repo-lease and review.
#   --prune   for untracked offenders: drop the target-dir line, keeping any
#             other settings in the file; delete the file if nothing else is
#             left. (Untracked clobbers are the bulk of sys-check's count.)
# Env: DEV_TREE
set -u

DEV_TREE="${DEV_TREE:-$HOME/dev/src/github.com/WyattAu}"
apply=0
prune=0
limit=0
while [ $# -gt 0 ]; do
    case "$1" in
        --apply) apply=1 ;;
        --prune) prune=1 ;;
        --limit) limit="${2:-0}"; shift ;;
        *) echo "usage: $0 [--apply] [--prune] [--limit N]" >&2; exit 2 ;;
    esac
    shift
done

committed=()
localhits=()
untracked=()
while IFS= read -r f; do
    repo=${f%%/.cargo/*}
    rel=${f#"$repo/"}
    if git -C "$repo" ls-files --error-unmatch "$rel" >/dev/null 2>&1; then
        if git -C "$repo" show "HEAD:$rel" 2>/dev/null \
            | grep -qE 'target-dir[[:space:]]*=[[:space:]]*"/'; then
            committed+=("$repo|$rel")
        else
            localhits+=("$repo|$rel")
        fi
    else
        untracked+=("$f")
    fi
done < <(find "$DEV_TREE" -maxdepth 4 -path '*/.cargo/config*' -type f -print0 2>/dev/null \
         | xargs -0 -r grep -lE 'target-dir[[:space:]]*=[[:space:]]*"/' 2>/dev/null)

echo "cargo-config-sweep - $DEV_TREE"
echo "  committed : ${#committed[@]} (HEAD carries the path)"
echo "  local     : ${#localhits[@]} (tracked, HEAD clean -> janitor territory)"
echo "  untracked : ${#untracked[@]}"
echo
if [ ${#committed[@]} -gt 0 ]; then
    echo "committed offenders (repo/file):"
    printf '%s\n' "${committed[@]}" | sort | head -40
    [ ${#committed[@]} -gt 40 ] && echo "  ... $(( ${#committed[@]} - 40 )) more"
fi
if [ ${#localhits[@]} -gt 0 ]; then
    echo
    echo "local clobbers - run scripts/cargo-config-janitor.sh to revert:"
    printf '%s\n' "${localhits[@]}" | cut -d'|' -f1 | sort -u | head -20
fi

if [ "$prune" -eq 1 ]; then
    n=0
    echo
    for f in "${untracked[@]}"; do
        [ -f "$f" ] || continue
        sed -i -E '/^[[:space:]]*target-dir[[:space:]]*=[[:space:]]*"\/home\//d' "$f"
        if ! grep -vE '^[[:space:]]*(#|$|\[[^]]*\][[:space:]]*$)' "$f" | grep -q .; then
            rm -f "$f"
            rmdir "$(dirname "$f")" 2>/dev/null || true
        fi
        # the old janitor also added this path to .git/info/exclude; drop
        # that side effect so a future legit local config is not hidden
        repo=$(git -C "$(dirname "$(dirname "$f")")" rev-parse --show-toplevel 2>/dev/null)
        if [ -n "$repo" ] && [ -f "$repo/.git/info/exclude" ]; then
            sed -i '\|^\.cargo/config\.toml$|d' "$repo/.git/info/exclude"
        fi
        n=$((n + 1))
        if [ "$limit" -gt 0 ] && [ "$n" -ge "$limit" ]; then
            echo "  limit $limit reached"
            break
        fi
    done
    echo "  pruned $n untracked clobber(s) (target-dir line removed; file kept if it had other settings)"
fi

if [ "$apply" -eq 1 ]; then
    n=0
    echo
    for entry in "${committed[@]}"; do
        repo=${entry%%|*}
        rel=${entry#*|}
        f="$repo/$rel"
        [ -f "$f" ] || continue
        sed -i -E '/^[[:space:]]*target-dir[[:space:]]*=[[:space:]]*"\/home\//d' "$f"
        if git -C "$repo" add "$rel" \
            && git -C "$repo" commit -q -m \
               "chore: drop absolute cargo target-dir (inc-accessctl-cargo-target-abs-path)"; then
            echo "  committed $repo/$rel"
            n=$((n + 1))
        else
            echo "  FAILED $repo/$rel" >&2
        fi
        if [ "$limit" -gt 0 ] && [ "$n" -ge "$limit" ]; then
            echo "  limit $limit reached"
            break
        fi
    done
    echo "  $n repo(s) committed locally; push via the normal repo-lease flow"
fi
