---
name: strangler-migration
description: Replace a running system with a new one without a big-bang cutover - dual-run and compare, switch reads, switch writes, then delete the old path. Use when migrating a service, stack, crate, config, or data store from an old implementation to a new one (e.g. Prometheus to VictoriaMetrics, promtail to Vector, one monitoring stack to another, a legacy crate to a kit), or when asked to plan a migration, write a cutover/rollback plan, or prove a replacement is equivalent before deleting the old thing.
---

# Strangler Migration

Never swap a live system in one step. Grow the new one around the old
one until the old one has nothing left to do, then delete it. Every
phase below produces evidence; the next phase is not allowed without it.

## Phases

| Phase | Action | Evidence to keep | Rollback |
|---|---|---|---|
| 0. Contract | Write down what the old system promises: inputs, outputs, side effects, SLIs, consumers. | The contract doc / test list | n/a |
| 1. Shadow | Run the new path in parallel, write-only or dry-run. Old path stays authoritative. | Both outputs for the same inputs | kill the new process |
| 2. Compare | Diff old vs new outputs on real traffic (tolerance per field, not "looks similar"). | Diff report, mismatch count, accepted deltas | none needed |
| 3. Read switch | Serve reads from the new path; keep writes on the old one. | Query/latency/error comparison | flip the read pointer back |
| 4. Write switch | Make the new path the single writer. Old path goes read-only. | No dual-writer window, backfill verified | flip the write pointer back |
| 5. Delete | Remove the old path, its config, its timer, its image, its docs. | Deletion commit + a `everything still green` run | restore from backup |

## Invariants

- **One authoritative writer at any moment.** Dual-write is allowed only in

  phase 1-2 and only with a bounded window; two writers produce two truths.

- **Equivalence is measured, not claimed.** Same input corpus, same

  comparison script, recorded mismatch budget.

- **Backfill before read switch, verify after.** Row/series counts, checksums,

  and a spot query from each consumer.

- **The old path is deleted in the same effort.** A migration that leaves

  the old stack running has doubled the estate, not migrated it.

- **Every phase has a rollback that takes minutes**, not a restore from

  yesterday's backup.

- **Gate on outcomes, not intentions**: the canary's error rate, not the

  PR's approval.

## Estate examples

- Monitoring convergence (2026-12-21..30): dotfiles `truenas/` stack copy was

  the old path; `SimpleInfrastructureStack/stacks/monitoring` is canonical.
  The copy was deleted and its README turned into a pointer.

- NAS VictoriaMetrics scrape redesign (2026-12-30): the NAS held a 20-job

  scrape config from before the services01 migration; every container-name
  target failed (up=0) and vmalert (datasource = NAS) raised 8 phantom Down
  alerts. Strangler evidence: same target probed from both VMs produced
  up=1 (services01) vs up=0 (NAS) at identical timestamps -> NAS config cut
  to self-scrape only. See SIS docs/incident-2026-12-27*.md

- promtail -> Vector: run both against journald, compare line counts per

  unit, switch the VictoriaLogs sink, then remove promtail.

- Crate migration: old crate and kit both implement the trait; run the

  conformance suite against both, switch consumers, then deprecate.

## Database migrations: expand-contract

Schema changes follow the same strangler shape, never a single rewrite:

1. **Expand**: add the new column/table/index (nullable, nothing reads it yet).
2. **Dual-write**: write both old and new shapes; backfill in batches.
3. **Verify**: compare old vs new for a full cycle (counts, checksums, sample diffs).
4. **Switch reads** to the new shape.
5. **Contract**: drop the old column/table and the dual-write code.

Never rename in place: a rename is expand + backfill + switch + contract.
Every step is independently deployable and rollback-safe, and the migration
test runs restore-then-migrate, not migrate-on-empty.

## Anti-patterns

- Big-bang cutover with a backup as the rollback.
- "Temporary" dual-write that outlives the migration.
- Comparing dashboards instead of raw outputs.
- Deleting the old path before the new one has run a full cycle

  (a week, a month-end, a reboot).

- Migrating two things at once, so a failure has two possible causes.
