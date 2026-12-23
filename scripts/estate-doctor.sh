#!/usr/bin/env bash
# estate-doctor.sh - one read-only health pass across the local estate.
#
# Composes the existing gates instead of duplicating them: sys-check,
# mcp-doctor, gitleaks, chezmoi drift, disk headroom, docker health,
# systemd failed units, user timers, swap pressure, cargo-target placement.
# Evidence is kept in ~/.cache/estate-doctor/ so a verdict can be audited.
#
# Usage: estate-doctor.sh [--quick]   (--quick skips sys-check)
# Exit:  0 = no failures, 1 = at least one FAIL
set -u

quick=0
[ "${1:-}" = "--quick" ] && quick=1
LOG="${XDG_CACHE_HOME:-$HOME/.cache}/estate-doctor"
mkdir -p "$LOG"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

pass=0 warn=0 fail=0 skip=0
failed_n=0 coredump_n=0 drift_n=0
report() { printf '  %-5s %-24s %s\n' "$1" "$2" "$3"; }
ok()   { report PASS "$1" "$2"; pass=$((pass + 1)); }
meh()  { report WARN "$1" "$2"; warn=$((warn + 1)); }
bad()  { report FAIL "$1" "$2"; fail=$((fail + 1)); }
nope() { report SKIP "$1" "$2"; skip=$((skip + 1)); }

echo "estate-doctor $(date '+%F %T') on $(hostname)"

# 1. sys-check - the hourly gate; the doctor just asks it again on demand.
if [ "$quick" -eq 1 ]; then
    nope sys-check "--quick"
elif command -v sys-check >/dev/null 2>&1; then
    out="$LOG/sys-check.log"
    if timeout 180 sys-check >"$out" 2>&1; then
        ok sys-check "green (log: $out)"
    else
        n=$(grep -c '✗' "$out" 2>/dev/null || true)
        bad sys-check "${n:-?} failing check(s) - $out"
        grep '✗' "$out" 2>/dev/null | head -3 | sed 's/^/          /'
    fi
else
    nope sys-check "not on PATH"
fi

# 2. mcp-doctor - audits the OpenCode MCP fleet (cheap probes, no --deep).
if command -v mcp-doctor >/dev/null 2>&1; then
    out="$LOG/mcp-doctor.log"
    if timeout 90 mcp-doctor >"$out" 2>&1; then
        ok mcp-doctor "$(tail -1 "$out" | cut -c1-60)"
    else
        rc=$?
        bad mcp-doctor "exit $rc - $(tail -1 "$out" | cut -c1-50) ($out)"
    fi
else
    nope mcp-doctor "not installed"
fi

# 3. gitleaks - secrets in the chezmoi working tree (never the full history).
if command -v gitleaks >/dev/null 2>&1; then
    rep="$LOG/gitleaks.json"
    timeout 180 gitleaks dir --no-banner --redact -f json -r "$rep" \
        "$HOME/.local/share/chezmoi" >/dev/null 2>&1
    rc=$?
    n=$(jq 'length' "$rep" 2>/dev/null || echo '?')
    case "$rc" in
        0) ok gitleaks "no leaks" ;;
        1) bad gitleaks "$n finding(s) - $rep" ;;
        *) meh gitleaks "scan error (exit $rc) - $rep" ;;
    esac
else
    nope gitleaks "not installed"
fi

# 4. chezmoi drift - source vs disk.
if command -v chezmoi >/dev/null 2>&1; then
    out="$LOG/chezmoi.diff"
    timeout 60 chezmoi diff >"$out" 2>&1
    n=$(wc -l < "$out")
    drift_n=$n
    if [ "$n" -eq 0 ]; then
        ok "chezmoi drift" "clean"
    else
        meh "chezmoi drift" "$n diff line(s) pending apply - $out"
    fi
else
    nope "chezmoi drift" "chezmoi not installed"
fi

# 5. disk headroom.
disk_check() {
    local target=$1 pct
    pct=$(df -P "$target" 2>/dev/null | awk 'NR==2{gsub("%","",$5); print $5}')
    if [ -z "${pct:-}" ]; then
        nope "disk $target" "not mounted"
    elif [ "$pct" -ge 95 ]; then
        bad "disk $target" "${pct}% used"
    elif [ "$pct" -ge 85 ]; then
        meh "disk $target" "${pct}% used"
    else
        ok "disk $target" "${pct}% used"
    fi
}
disk_check /
[ -d /fast ] && disk_check /fast

# 6. docker - unhealthy or restart-looping containers.
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    unhealthy=$(timeout 10 docker ps -a --filter health=unhealthy --format '{{.Names}}' | wc -l)
    restarting=$(timeout 10 docker ps --filter status=restarting --format '{{.Names}}' | wc -l)
    if [ "$unhealthy" -eq 0 ] && [ "$restarting" -eq 0 ]; then
        ok docker "no unhealthy/restarting containers"
    else
        meh docker "$unhealthy unhealthy, $restarting restarting"
    fi
else
    nope docker "daemon not reachable"
fi

# 7. systemd failed units (system + user). Transient coredump
# processors are a WARN; anything else is a FAIL.
sysfail=$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | head -20)
userfail=$(systemctl --user --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | head -20)
allfail=$(printf '%s\n%s\n' "$sysfail" "$userfail" | sed '/^$/d')
hard=$(printf '%s\n' "$allfail" | grep -v '^drkonqi-' | head -5)
soft=$(printf '%s\n' "$allfail" | grep '^drkonqi-' | wc -l)
if [ -z "$allfail" ]; then
    ok systemd "no failed units"
else
    [ -n "$hard" ] && bad systemd "failed: $(printf '%s' "$hard" | xargs)"
    [ "$soft" -gt 0 ] && meh systemd "$soft coredump processor unit(s) failed"
fi
failed_n=$(printf '%s\n' "$allfail" | sed '/^$/d' | wc -l)
coredump_n=$soft

# 8. load-bearing user timers (only where the unit is deployed).
for unit in disk-janitor.timer disk-alert.timer fleet-watch.timer; do
    [ -f "$HOME/.config/systemd/user/$unit" ] || continue
    if systemctl --user is-active --quiet "$unit" 2>/dev/null; then
        ok "timer $unit" "active"
    else
        meh "timer $unit" "deployed but inactive"
    fi
done

# 9. swap pressure (zram + disk).
st=$(free -b | awk '/^Swap:/{print $2}')
su=$(free -b | awk '/^Swap:/{print $3}')
if [ "${st:-0}" -gt 0 ]; then
    pct=$((su * 100 / st))
    if [ "$pct" -ge 75 ]; then
        bad swap "${pct}% used"
    elif [ "$pct" -ge 50 ]; then
        meh swap "${pct}% used"
    else
        ok swap "${pct}% used"
    fi
else
    nope swap "none configured"
fi

# 10. cargo-target must be the /fast bind mount, never a real boot-disk dir.
ct="$HOME/.cache/cargo-target"
if [ -e "$ct" ]; then
    tgt=$(findmnt -n -o TARGET -T "$ct" 2>/dev/null)
    src=$(findmnt -n -o SOURCE -T "$ct" 2>/dev/null | cut -d'[' -f1)
    fastsrc=$(findmnt -n -o SOURCE -T /fast 2>/dev/null | cut -d'[' -f1)
    if [ "$tgt" = "$ct" ] && [ -n "$src" ] && [ "$src" = "$fastsrc" ]; then
        ok cargo-target "bind mount of /fast ($src)"
    elif [ "$tgt" = "$ct" ]; then
        meh cargo-target "separate mount, not /fast ($src vs ${fastsrc:-none})"
    else
        bad cargo-target "plain dir on ${tgt:-unknown} - inc-cargo-target-real-dir-regression"
    fi
else
    nope cargo-target "absent"
fi

# 11. Package drift: host_vars declares it, pacman should have it.
pd="$HOME/.local/share/chezmoi/scripts/package-drift.py"
if [ -x "$pd" ]; then
    if timeout 120 "$pd" > "$LOG/package-drift.log" 2>&1; then
        ok package-drift "all declared packages installed"
    else
        meh package-drift "declared packages missing - $LOG/package-drift.log"
    fi
fi

# 12. History ratchet: keep the last 200 runs and name regressions.
hist="$LOG/history.tsv"
prev=$(tail -1 "$hist" 2>/dev/null || true)
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$(date -u +%FT%TZ)" "$pass" "$warn" "$fail" "$skip" \
    "$failed_n" "$coredump_n" "$drift_n" >> "$hist"
tail -n 200 "$hist" > "$hist.tmp" && mv "$hist.tmp" "$hist"
if [ -n "$prev" ]; then
    IFS=$'\t' read -r -a prevf <<< "$prev"
    pts=${prevf[0]:-?}
    pf=${prevf[3]:-0}
    pfu=${prevf[5]:-0}
    pcd=${prevf[6]:-0}
    pdr=${prevf[7]:-0}
    if [ "$failed_n" -gt "$pfu" ] || [ "$coredump_n" -gt "$pcd" ]; then
        report TREND "units/coredumps" \
            "since $pts: failed $pfu->$failed_n, coredumps $pcd->$coredump_n"
        warn=$((warn + 1))
    fi
    if [ "$fail" -gt "$pf" ]; then
        report TREND "fail count" "$pf->$fail"
    fi
    if [ "$drift_n" -gt "$pdr" ]; then
        report TREND "chezmoi drift" "$pdr->$drift_n lines"
    fi
fi

echo
printf 'doctor: %d pass, %d warn, %d fail, %d skip\n' "$pass" "$warn" "$fail" "$skip"
[ "$fail" -eq 0 ]
