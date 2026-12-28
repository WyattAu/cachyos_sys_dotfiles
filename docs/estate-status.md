# Estate status — generated from the live estate, 2026-12-28

Run `scripts/estate-status.sh` to regenerate. Sources: live probes over SSH,
VictoriaMetrics/VictoriaLogs health endpoints, docker state on services01.

## Services (services01, VM 165)

| Check | State |
|---|---|
| Forgejo `/api/healthz` | 200 (one 429 rate-limit burst on 12-28, recovered) |
| VictoriaMetrics `:8428/health` | 200 (restarted 12-28 after exit-255 outage) |
| VictoriaLogs `:9428/health` | OK |
| vmalert | 30 groups, 0 rule errors, `absent_signals` live, notifier OK after IP re-pin (`fc1f632`) |
| Firing alerts | 0 firing / 10 pending (expected: pending `for:` windows + two real gaps below) |

## Known-degraded

| Item | State | Action |
|---|---|---|
| Backup metrics missing | `sis_backup_last_success` absent → `BackupMetricGone` pending (26h `for` window) | NAS restic job writes the textfile; NAS SSH is down, so verify from console |
| `estate_systemd_failed_units` present but `HostMetricsGone` was pending | stale from the VM outage; resolves on next eval | none |
| `security-cf-workers-bouncer` | stopped deliberately: binary missing, CF token unset | restore binary + token, then re-enable |
| `project-management-async` | 3 restarts (celery guard after postgres 16 pin) | watch once |
| swap on services01 | none | add zram for pressure headroom |
| NAS SSH (`ferro_test` key) | publickey rejected since 2026-12-21 | operator console: check sshd/StrictModes |
| 4 hosts unreachable | docker01, docker02, m710q, gpu-lab powered off | expected, verify quarterly |

## Incidents

- **2026-12-27/28 monitoring silent outage**: VM container exited 255 (no
  panic/OOM — daemon-level event), alertmanager recreated on a new IP, and the
  compose `extra_hosts` static pin left vmalert's notifier dead for ~32h while
  dashboards looked fine. Fixed live and in canon (`fc1f632`); RCA with
  actions in SIS `docs/incident-2026-12-27-monitoring-pipeline-silent-outage.md`.
  The P0 action — deploy `estate-watchdog` — is still pending the workstation
  sudo apply.

## Recently fixed

- VictoriaLogs 9428 publish restored; zfs-exporter `user: root` (crash loop, 1552 restarts) — canon `63daafe`
- alertmanager extra_hosts re-pin — canon `fc1f632`
- project-management-postgres pinned `postgres:16-alpine` (PG16/17 data-dir mismatch)
- NAS monitoring stack recovered (root-owned data dirs, two stale image pins) → 15 services healthy
- metrics-kit name lint + fuzz corpus; estate catalog/coverage/SPOF instruments (dotfiles)
