#!/bin/bash
# fleet-watch - preemptive guards. Never acts (no kills, no freezes):
# only watches and pages via ntfy (topic acts as the secret).
#   1 PSI memory pressure      (page at 10% avg10, 10-min cooldown)
#   2 crash-loop coredumps     (>=3 same exe in 10 min, 10-min cooldown)
#   3 unit restart-loop miner  (any unit whose NRestarts grew >100/day)
#   4 local disk canaries      (/ and /fast at 95%, hourly cooldown)
#   5 NAS probe                (every 10 min: reachable, pool ENOSPC<5G,
#                               degraded/faulted vdev -> page)
#   6 drive-trend projection   (media-error slope -> projected date)
# 2026-12-21: PSI threshold lowered 20 -> 10 (freeze-grade pressure on
# this box starts ~10%, measured 2026-12-21); miners added after the
# tachyon 13,705-restart and aileron 460-abort incidents.
set -u
NTFY="https://ntfy.sh/wyattau-infra-0e92568ce5d04343c3b796ed558a04b9"
STATE=/tmp/opencode/fleet-watch.state
KEY=/home/wyatt/.ssh/id_ed25519_ferro_test
NAS=truenas_admin@192.168.0.110
mkdir -p "$STATE" 2>/dev/null
page() { curl -sf -m 10 -d "$1" "$NTFY" > /dev/null || true; }
# cooldown <key> <seconds>: true when the last page for key is older than N
cool() { local last; last=$(cat "$STATE/$1" 2>/dev/null || echo 0); \
         [ $(( $(date +%s) - last )) -ge "$2" ] && { echo "$(date +%s)" > "$STATE/$1"; return 0; }; return 1; }

# 1. PSI memory pressure
psi10=$(awk '/some/{for(i=1;i<=NF;i++) if ($i ~ /^avg10=/) {sub("avg10=","",$i); print $i}}' /proc/pressure/memory 2>/dev/null)
psi10=${psi10:-0}
awk -v p="$psi10" 'BEGIN{exit !(p+0>10)}' && cool psi 600 && \
  page "⚠️ MEMORY PRESSURE: PSI some avg10=${psi10}% - batch thrash, desktop at risk"

# 1b. negative-nice demotion: any user process at nice < 0 (except the
# desktop) gets reniced to 0 within a minute of spawning. The legacy -4
# applier re-strikes on every boot and every spawn; hourly janitor sweeps
# left a window. NEVER SIGSTOP by nice class (inc-mass-sigstop-desktop-freeze)
# - renice only changes priority, it never freezes.
for pid in $(ps -eo uid,pid,nice,comm | awk '$1 == 1000 && $3 + 0 < 0 && $4 !~ /^(kwin_wayland|kwin_wayland_wr|plasmashell|Xwayland|Xorg|systemd|ksplash|fleet-watch)/ {print $2}'); do
  renice -n 0 -p "$pid" >/dev/null 2>&1 && echo "demoted pid $pid -> 0"
done

# 2. crash-loop: >=3 coredumps of the same exe in the last 10 minutes
recent=$(coredumpctl list --since "-10 min" --no-pager 2>/dev/null | awk '{print $7}' | sort | uniq -c | sort -rn | head -1)
rc=$(echo "${recent:-0}" | awk '{print $1}')
exe=$(echo "${recent:-x}" | awk '{print $2}')
[ "${rc:-0}" -ge 3 ] 2>/dev/null && cool "loop-$exe" 600 && \
  page "🔁 CRASH LOOP: $exe aborted $rc times in 10min"

# 3. unit restart-loop miner: NRestarts > 100 (counter is cumulative per unit)
while read -r unit count; do
  [ "${count:-0}" -gt 100 ] 2>/dev/null || continue
  cool "rst-$unit" 86400 && page "🔁 UNIT LOOP: $unit restarted $count times"
done < <(systemctl --user list-units --no-legend --no-pager '*.service' 2>/dev/null | awk '{print $1}' | \
         xargs -r systemctl --user show -p Id -p NRestarts 2>/dev/null | \
         awk -F= '/^Id=/{id=$2} /^NRestarts=/{if ($2+0>100) print id, $2}')

# 4. local filesystem canaries
df -h / /fast 2>/dev/null | tail -2 | awk 'NR>0{print $6, $5}' | while read -r target pct; do
  case "$pct" in *%) pct=${pct%\%};; *) continue;; esac
  [ "$pct" -ge 95 ] 2>/dev/null && cool "fs-${target//\//_}" 3600 && page "💾 DISK: $target at $pct"
done

# 5. NAS probe every 10 min (ssh per minute is wasteful)
if [ $(( $(date +%M) % 10 )) -eq 0 ]; then
  nas=$(timeout 8 ssh -i "$KEY" -o ConnectTimeout=4 -o BatchMode=yes "$NAS" \
    "zfs list -H -o avail pool_HDD_x2 2>/dev/null; zpool status -x pool_HDD_x2 2>/dev/null | head -1" 2>/dev/null)
  if [ -z "$nas" ]; then
    cool nas-unreachable 3600 && page "📡 NAS 192.168.0.110 unreachable"
  else
    avail=$(echo "$nas" | head -1)
    avail_g=$(awk -v a="$avail" 'BEGIN{printf "%d", a/1024/1024/1024}')
    [ "${avail_g:-99}" -lt 5 ] && cool nas-full 3600 && page "💾 NAS pool: ${avail_g}G free"
    echo "$nas" | tail -1 | grep -q "all pools are healthy" || \
      { echo "$nas" | tail -1 | grep -qE "DEGRADED|FAULTED|UNAVAIL" && cool nas-degraded 3600 && \
        page "💾 NAS pool DEGRADED/FAULTED: $(echo "$nas" | tail -1 | cut -c1-80)"; }
  fi
fi

# 6. drive-trend projection: media-error slope -> projected replacement date
trend=/home/wyatt/.local/share/drive-trend.log
if [ -f "$trend" ]; then
  awk '
    /media_errors=/ {
      for (i = 1; i <= NF; i++) if ($i ~ /^media_errors=/) { v = $i; sub("media_errors=", "", v); if (v ~ /^[0-9]+$/) { n++; if (n == 1) { first = v; t0 = $1 " " $2 } last = v; t1 = $1 " " $2 } }
    }
    END {
      if (n >= 2 && last + 0 > first + 0) {
        cmd = "date -d \"" t0 "\" +%s"; cmd | getline s0; close(cmd)
        cmd = "date -d \"" t1 "\" +%s"; cmd | getline s1; close(cmd)
        days = (s1 - s0) / 86400; rate = (last - first) / days
        if (rate > 0) printf "media_errors %s -> %s over %.0f days (%.2f/day): 1000-error threshold in ~%.0f days\n", first, last, days, rate, (1000 - last) / rate
        else print "media_errors flat:", first, "->", last
      } else print "drive trend:", (n ? "flat at " last : "no data")
    }' "$trend" 2>/dev/null > "$STATE/drive-proj.tmp"
  proj=$(cat "$STATE/drive-proj.tmp" 2>/dev/null)
  case "$proj" in *"in ~"*) days=$(echo "$proj" | grep -oE 'in ~[0-9]+ days' | grep -oE '[0-9]+'); \
      [ "${days:-999}" -lt 60 ] && cool drive-replace 604800 && page "💾 DRIVE: $proj" ;; esac
fi

# 7. local-heavy-build probe: rustc/cargo at nice 19 running >15 min = a
# workspace test that should have offloaded to hosting01 (offload-build.sh).
# One line per exceed, 1h cooldown. 2026-12-22.
sweep=$(ps -eo pid,nice,etime,comm | awk '$2=="rustc" || $2=="cargo" {print}' | awk '$1==19 && strtonum($3) > 900')
if [ -n "$sweep" ]; then
  n=$(echo "$sweep" | wc -l)
  oldest=$(echo "$sweep" | awk '{print $4}' | sort | head -1)
  key="local-build"; last=$(cat "$STATE/$key" 2>/dev/null || echo 0)
  now=$(date +%s); [ $((now-last)) -ge 3600 ] && {
    page "🏗️ LOCAL BUILD: $n rustc/cargo workers >15 min on the workstation - should have offloaded (offload-build.sh)"
    echo "$now" > "$STATE/$key"
  }
fi
exit 0
