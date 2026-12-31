# Estate status - generated 2026-12-31 11:13 UTC by scripts/estate-status.sh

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
| Alerts | 0 firing, 5 pending |
| Watchdog on services01 | active |
| Watchdog on workstation (LAN probe) | active |
| Pin-drift guard (estate-repin-check) | active |

## Standing degraded items (verified 2026-12-31)

- NAS SSH: FIXED (ferro_test key works again; cause unknown - possibly
  transient sshd state). Service catalog ran against the NAS successfully.
- backup metrics: FIXED. NAS node_exporter container deployed (prom
  node-exporter v1.9.1, textfile dir mounted, port 9100); services01 VM
  scrapes it as nas-node-exporter. sis_backup_last_success + offsite now
  flow (backup ran 03:00, offsite push OK per ferro-backup log).
- security-cf-workers-bouncer: FIXED AND RUNNING (2026-12-31). Full chain
  root-caused: missing /etc/crowdsec/bouncers mount, token YAML schema
  (account-level, not zones-nested), and lost CrowdSec bouncer registration
  (cscli bouncers add + fresh key). Up 4+ min, 0 fatals, registered and
  pulling via api-key. See SIS docs/incident-2026-12-30-* bouncer section.
- docker01 (192.168.0.127) and docker02 (.129) are UP (ping + cadvisor
  scrape green). m710q/gpu-lab still down (expected).
- swap on services01: 8G swapfile ACTIVE since 12-30 (another session
  added it; zram unnecessary now).
