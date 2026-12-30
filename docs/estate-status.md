# Estate status - generated 2026-12-30 16:51 UTC by scripts/estate-status.sh

Derived, not hand-written: every number below comes from a live probe at
generation time. Re-run `scripts/estate-status.sh` to refresh.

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
| VictoriaMetrics (from http://192.168.0.136:8428) | HTTP 200 |
| VictoriaLogs (from http://192.168.0.136:9428) | HTTP 200 |
| Forgejo healthz | HTTP 200 |
| vmalert rule groups | 30 (errors: 0, absent_signals: yes) |
| Alerts | 0 firing, 7 pending |
| Watchdog on services01 | active |
| Watchdog on workstation (LAN probe) | active |
| Pin-drift guard (estate-repin-check) | active |

## Standing degraded items (verify each visit)

- backup textfile metric absent (NAS restic job unreachable while NAS SSH is down)
- security-cf-workers-bouncer stopped (binary + CF token missing)
- services01 has no swap (zram pending)
- NAS SSH key rejected since 2026-12-21 (operator console task)
- docker01/docker02/m710q/gpu-lab powered off (verify quarterly)
