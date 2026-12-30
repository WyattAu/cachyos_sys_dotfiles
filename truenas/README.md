# TrueNAS monitoring (retired copy)

This directory is retired. It held an early standalone VictoriaMetrics +
vmalert + alertmanager stack that was never the deployed one.

- **Canonical source**: `WyattAu/SimpleInfrastructureStack`,

  `stacks/monitoring/` (checkout:
  `~/dev/src/github.com/WyattAu/SimpleInfrastructureStack/stacks/monitoring`).

- **Deployed on the NAS**: `/mnt/pool_HDD_x2/infra/stacks/stacks/monitoring`.

Host-side agents, the observability deadman and the Vector log pipeline live
in this repo under `ansible/roles/monitoring/` and `scripts/` (variables in
`ansible/host_vars/common.yml`).

Do not add a second monitoring stack here; extend the canonical one instead.
