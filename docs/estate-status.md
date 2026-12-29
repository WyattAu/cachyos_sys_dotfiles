# Estate status — generated 2026-12-29 02:58 UTC by scripts/estate-status.sh

## Pipeline health (live probes)

| Check | Result |
|---|---|
| VictoriaMetrics (http://192.168.0.136:8428) | HTTP 200 |
| VictoriaLogs (http://192.168.0.136:9428) | HTTP 200 |
| Forgejo healthz | HTTP 000 |
| vmalert rule groups | 30 (errors: 0, absent_signals: yes) |
| Alerts | 2 firing, 9 pending |
| Watchdog on services01 | active |
| Watchdog on workstation (LAN probe) | active |

## Standing degraded items (verify each visit)

- backup textfile metric absent (NAS restic job unreachable while NAS SSH is down)
- security-cf-workers-bouncer stopped (binary + CF token missing)
- services01 has no swap (zram pending)
- NAS SSH key rejected since 2026-12-21 (operator console task)
- docker01/docker02/m710q/gpu-lab powered off (verify quarterly)
