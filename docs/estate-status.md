# Estate status — generated from the live estate, 2026-12-26

Run `scripts/estate-status.sh` to regenerate. Sources: live probes over SSH,
VictoriaMetrics/VictoriaLogs health endpoints, docker state on services01.

## Services (services01, VM 165)

| Check | State |
|---|---|
| Forgejo `/api/healthz` | 200 |
| VictoriaMetrics `:8428/health` | 200 |
| VictoriaLogs `:9428/health` | OK (port publish restored 2026-12-26) |
| vmalert | 30 rule groups loaded, 0 rule errors, `absent_signals` live |
| Firing alerts | 0 |
| Grafana / Traefik / tunnel | up (tunnel self-heals; 64 clean restarts observed) |

## Known-degraded

| Item | State | Action |
|---|---|---|
| `security-cf-workers-bouncer` | stopped deliberately: binary missing on host, CF token unset | restore binary + token, then re-enable |
| `project-management-async` | 3 restarts (celery guard after the postgres 16 pin fix) | watch once; investigate if it repeats |
| swap on services01 | none (8→12 GB ballooned fix was applied 2026-12-25) | add zram for pressure headroom |
| NAS SSH (`ferro_test` key) | publickey rejected since 2026-12-21 | operator console: check sshd/StrictModes |
| 4 hosts unreachable | docker01, docker02, m710q, gpu-lab powered off | expected per operator, verify quarterly |

## Recently fixed (this week)

- VictoriaLogs `9428` publish lost on daemon restart → restored, committed to canon (`63daafe`)
- zfs-exporter 1552-restart crash loop (shim drops privileges) → `user: root`, healthy
- cf-workers-bouncer 1545-restart loop (missing binary/token) → stopped, restart=no
- project-management-postgres PG16/17 data-dir mismatch → pinned `postgres:16-alpine`
- NAS monitoring stack (was: Grafana crash-loop, root-owned data dirs, two stale image pins) → 15 services healthy
- `absent()` alert group → live in vmalert
