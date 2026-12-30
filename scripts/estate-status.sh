#!/usr/bin/env bash
# estate-status.sh - regenerate docs/estate-status.md from the live estate.
#
# Probes the monitoring pipeline on services01 (health endpoints, vmalert
# rule surface, firing/pending alerts), checks the local watchdog timer, and
# renders docs/estate-status.md with a timestamp. Read-only everywhere.
# Alert counts come from vmalert's rule states, not the ALERTS series: the
# ALERTS time series only carries state transitions, so a rule that fires and
# resolves between scrapes never appears there.
set -u

SIS_HOST="${SIS_HOST:-wyatt@192.168.0.136}"
SIS_KEY="${SIS_KEY:-$HOME/.config/opencode/keys/hosting01-deploy-ed25519}"
VM_URL="${VM_URL:-http://192.168.0.136:8428}"
VL_URL="${VL_URL:-http://192.168.0.136:9428}"
OUT="${OUT:-$(cd "$(dirname "$0")/.." && pwd)/docs/estate-status.md}"

probe() {  # url -> http code
    curl -s -o /dev/null -w '%{http_code}' --max-time 8 "$1" 2>/dev/null || echo 000
}

vm=$(probe "$VM_URL/health")
vl=$(probe "$VL_URL/health")

vmalert_json=$(ssh -i "$SIS_KEY" -o BatchMode=yes -o ConnectTimeout=10 "$SIS_HOST" \
    'sudo -n docker exec monitoring-vmalert wget -qO- http://127.0.0.1:8880/api/v1/rules' 2>/dev/null)
rules=$(printf '%s' "$vmalert_json" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
    g = d["data"]["groups"]
    errs = sum(1 for gr in g for r in gr["rules"] if r.get("lastError"))
    states = {}
    for gr in g:
        for r in gr["rules"]:
            states[r.get("state", "inactive")] = states.get(r.get("state", "inactive"), 0) + 1
    absent = "yes" if any(gr["name"] == "absent_signals" for gr in g) else "MISSING"
    n_firing = states.get("firing", 0)
    n_pending = states.get("pending", 0)
    print(f"{len(g)}|{errs}|{absent}|{n_firing}|{n_pending}")
except Exception:
    print("-|-|-|-|-")
')
IFS='|' read -r ngroups nerrs absent nfiring npending <<< "$rules"

forgejo=$(probe "https://forgejo.wyattau.com/api/healthz")
forgejo=${forgejo:-000}
# curl's %{http_code} can emit repeated zeros on connect failure; normalize.
forgejo=${forgejo:0:3}
wd_srv=$(ssh -i "$SIS_KEY" -o BatchMode=yes -o ConnectTimeout=10 "$SIS_HOST" \
    'systemctl is-active estate-watchdog.timer' 2>/dev/null)
wd_lan=$(systemctl --user is-active estate-watchdog.timer 2>/dev/null)
now=$(date -u '+%Y-%m-%d %H:%M UTC')

cat > "$OUT" <<EOF_ESTATE
# Estate status - generated $now by scripts/estate-status.sh

Derived, not hand-written: every number below comes from a live probe at
generation time. Re-run \`scripts/estate-status.sh\` to refresh.

Sources:

- VM/VL health + vmalert rules: services01 (192.168.0.136:8428/:9428/:8880)
- Watchdogs: estate-watchdog.timer on services01 (system) and on the
  workstation (user, LAN probe of the same endpoints)
- Pin-drift guard: estate-repin-check.timer on services01; script canon at
  SimpleInfrastructureStack ops/hosting/estate-repin-check.sh
- Incident background: SIS docs/incident-2026-12-27-monitoring-pipeline-silent-outage.md
  and docs/watchdog-verify-2026-12-29.md

## Pipeline health (live probes)

| Check | Result |
|---|---|
| VictoriaMetrics (from $VM_URL) | HTTP $vm |
| VictoriaLogs (from $VL_URL) | HTTP $vl |
| Forgejo healthz | HTTP $forgejo |
| vmalert rule groups | $ngroups (errors: $nerrs, absent_signals: $absent) |
| Alerts | $nfiring firing, $npending pending |
| Watchdog on services01 | $wd_srv |
| Watchdog on workstation (LAN probe) | $wd_lan |
| Pin-drift guard (estate-repin-check) | $(ssh -i "$SIS_KEY" -o BatchMode=yes -o ConnectTimeout=10 "$SIS_HOST" 'systemctl is-active estate-repin-check.timer' 2>/dev/null) |

## Standing degraded items (verify each visit)

- backup textfile metric absent (NAS restic job unreachable while NAS SSH is down)
- security-cf-workers-bouncer stopped (binary + CF token missing)
- services01 has no swap (zram pending)
- NAS SSH key rejected since 2026-12-21 (operator console task)
- docker01/docker02/m710q/gpu-lab powered off (verify quarterly)
EOF_ESTATE

echo "wrote $OUT"
[ "$vm" = "200" ] && [ "$vl" = "200" ] && [ "$nerrs" = "0" ]
