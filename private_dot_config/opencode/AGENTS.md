# Global rules

## MCP tool selection

Prefer MCP tools over guessing:

- **context7**: fetch current library/framework/API docs before writing or debugging code against a library. Resolve the library ID first, then query one concept per call.
- **gh_grep**: find real-world usage of an API or pattern across public GitHub code before inventing syntax.
- **duckduckgo.search**: current events, release notes, error messages with no obvious cause. Follow up with **fetch** to read a specific page.
- **fetch**: read a known URL when built-in webfetch is unavailable or truncated.
- **git** MCP: prefer for status/diff/log/staging inspection; use built-in shell for anything exotic.
- **github**: issues, PRs, releases, actions. Always paginate (5–10 items), set `minimal_output` where available, and call `get_me` before permission-sensitive operations.
- **memory**: store durable facts about the user, environment, and project decisions (entities + observations). Check it when context suggests prior work; keep entries small. Do not store secrets or ephemeral task state.
- **sequential-thinking**: for multi-step debugging or architecture decisions only — not routine edits.
- **playwright**: general browser automation/screenshots. The **aileron** tools are for the Aileron browser specifically; if aileron tools error with "connection refused", the Aileron browser is not running — say so instead of retrying.
- **time**: any "today", deadline, or timezone computation; never guess dates.

## Context discipline (always on)

- Locate before read: `grep -n` the symbol, then read ±40 lines. Whole-file
  reads only for files new to the task and under ~400 lines.
- Cap every command that can be large: `| head -40`, `| tail -20`, `rg -c`,
  `--jq`, `wc -l`. Filter first, widen once if needed.
- Delegate noise (broad searches, huge logs, multi-repo sweeps) to a
  subagent; require ≤15 lines plus `file:line` pointers, never a transcript.
- Durable state goes to a plan ledger (task | status | evidence | next),
  re-read first after compaction or restart.
- Answers are deltas: verdict first, changed lines + 2 context lines, no
  re-pasting. Tables for enumerable facts, prose for causal chains.
- Measure before claiming: `context_report.py` (session token/tool cost),
  `skill_audit.py` (skill load cost). Skills: estate-context-economy,
  estate-rigor-loop, estate-plan-ledger, estate-orchestrate.

## Dogfood first (always on)

- Before writing new code, check whether the WyattAu GitHub estate
  already has it: `gh search code --owner WyattAu "<keyword>"`, the
  local dev tree (`~/dev/src/github.com/WyattAu/`, 405 checkouts —
  consult the estate kit catalog first: L0/L1 crates.io kits, see
  skygauge docs/estate-kit-mapping.md), and the
  `estate-first` skill for the full workflow. Extend estate crates
  (one implementation, many consumers) instead of forking logic locally;
  prefer estate MCP servers (aileron-agent, osint-kit) over new tool
  surfaces. Say "dogfooded <crate>" in commits that consume estate code.
- External capability discovery is not reactive: the weekly
  fleet-capability-sweep timer writes
  `~/.local/share/fleet/discovery/latest.md` (skills.sh + GitHub +
  MCP registries, deduped against installed capabilities). Skim it at
  session start when hunting for a tool; anything interesting gets the
  penthera-style safety audit before install.

## Estate loops — clawdius (code evolution) + crawlkit (SEO/AEO)

Two standard loops exist; dispatch them for a repo instead of hand-
rolling scripts:

**clawdius evolution loop** (optimize code in a repo, verified):
```bash
clawdius evolve --seed <file.rs> --evaluator 'cargo test-script …' \
  --mutator llm --sandbox --workers 4 --islands 2 \
  --max-evaluations 200 --rng-seed 7 --print-champion
```
- Sandbox mode runs candidates in isolated git worktrees; the LLM
  mutator routes through the configured provider; cost-capped via
  ResourceGovernor. State persists to the estate.data envelope.
- Fleet variant: `clawdius fleet work . <slug> -- 'run clawdius evolve …'`
  dispatches it as a worktree task with collect/publish gates.

**crawlkit SEO/AEO loop** (site quality + AI-engine visibility):
```bash
crawlkit crawl https://site.example --max-pages 200 -o crawl-out/
crawlkit crawl https://site.example --max-pages 200 -o crawl-out2/   # later
crawlkit compare crawl-out/ crawl-out2/ --output diff.json
crawlkit report crawl-out/ --format html --output report.html
```
- Analyzers cover SEO (meta/schema/structured-data), AEO (agent
  discovery + agent readiness for AI engines), accessibility, and
  security headers — 271 registered analyzers.
- Recurring: `crawlkit schedule` on a crawlkit-api server, or a
  systemd timer running the crawl+compare pair.

**When to run which**: code too slow or flaky → clawdius evolve loop.
Public site quality/AEO visibility drifting → crawlkit loop. Both
write estate.data-enveloped state; both are gate-compatible (fleet
collect runs the gates).

**Blast-radius triage** (before choosing rigor): classify changes —
T1 research/offline tooling → lightweight gates; T2 control-plane/risk
→ full suite + dirty-machine testing (memory-starved, fault-injected);
T3 hot-path/execution → asm/synthesis audit of abstractions, sanitizers
(ASan/UBSan/miri), constraint-space tests (bounds, overflow, rounding),
and PCAP/RTL replay when hardware paths exist. Numeric code uses fixed-
point or checked arithmetic — no silent overflow on money-paths.

## Asynchronous execution — never block, never report mid-task

Local verification and CI gates are TIME GATES: a restart, a flaky
runner, or a month-end cache limit will interrupt a blocking wait.
The deeper failure: agents treat "report status" as a deliverable and
"wait" as an action. Rules:

- **DONE criteria before work**: every task states its concrete
  finished artifact (the merged PR, the directory with all files, the
  passing suite). The turn ends when that artifact exists — status
  updates are not deliverables. Tasks without DONE criteria: ask for
  them or define them first.
- **Complete, don't report**: finish the WHOLE task before the turn
  ends. Interim reports ("running X", "waiting on Y") are not
  turn-enders.
- **Waiting is work time**: a wait on gate X means starting the next
  queued task, never sleep-polling as the only action. Maintain a
  queue: gate-dependent work parks; independent work proceeds.
- **Detach, don't wait**: any verification expected over ~2 min runs
  detached (`setsid nohup … > log 2>&1 &`), writing to a log file.
  Poll the log between short slices of other work.
- **Offload long builds**: builds/tests over ~5 min go to hosting01
  (see Compute offloading above) via git push + ssh — their env is
  intact and 32-thread.
- **Report DONE or BLOCKED**: turns end with either the finished
  artifact or a BLOCKED state naming the exact unblock condition.
  Never "making progress".
- **CI gates are asynchronous by nature**: merge on the
  content-relevant subset green (compile + tests + audits for code;
  none of the gates are required for docs-only diffs). Never block a
  turn waiting on a Benchmark/SAST run — the flaky long-runners are
  documented, not content.
- **Watchdogs over hope**: for services that must stay up (gateways,
  pollers), install a systemd timer that restarts on missing health
  signals — manual restarts get forgotten. Anything that must happen
  later goes into a timer or a file, never into intention.

## Estate data standard (estate.data v1) — MANDATORY for persisted state

Every JSON file written as durable runtime state (configs, caches,
indexes, session stores — anything a tool saves and reads back later)
MUST use the estate data envelope, never a bare payload blob:

```json
{"fmt":"estate.data","ver":1,"kind":"<crate>.<purpose>","updated_at":"RFC3339","data":{…}}
```

- `kind` is a namespaced identifier; loaders validate it (a file of one
  kind is never loaded as another).
- `ver` is the payload schema version — bump on breaking payload
  changes; loaders reject newer versions than they know.
- Atomic writes (tmp + rename); corrupt/unknown files start empty but
  LOUD (log it — state loss is never silent).
- Deterministic serialization: maps as BTreeMap, so equal state equals
  equal bytes.
- Rust: use `clawdius-core`'s `datafmt` module (`save`/`load`) — do not
  hand-roll serde_json state files. New state files without the
  envelope are review blockers.

## Session hygiene

- Context is finite: paginate, cap output lengths, and avoid dumping large tool results.
- Old tool outputs may be pruned by compaction — re-read a file before editing it after long gaps.

## Estate devices & access (hardware, keys, services)

The homelab estate (TrueNAS NAS + R730 Proxmox + guests) has a full
device/access map in
`~/dev/src/github.com/WyattAu/SimpleInfrastructureStack/AGENTS.md`
(every opencode session under that tree reads it automatically). The key
paths: NAS `~/.ssh/id_ed25519_ferro_test` → truenas_admin@192.168.0.110;
R730/guests `~/.config/opencode/keys/hosting01-deploy-ed25519` →
root/wyatt@192.168.0.x; PVE/Forgejo/Cloudflare API tokens under
`~/.config/opencode/keys/`. Never paste key contents — paths only.

## Compute offloading to hosting01 (R730)

For cargo builds and test suites expected to exceed ~5 minutes on this
workstation, offload to hosting01 (32 threads, 39G RAM, 3.1T scratch,
rust 1.100) with one command:

    ~/.local/bin/offload-build.sh <local-repo> [command...]

Default command: `cargo build --release`. It pushes the current branch,
syncs `/root/src/<name>` on hosting01, runs the command DETACHED there
(never blocking this workstation), and prints the tail/scp commands for
progress and artifacts. The exit code lands as `EXIT=n` in
`/root/src/<name>/offload.log`. Uncommitted files stay local — commit
for full fidelity. Build artifacts accumulate in that repo's `target/`
on hosting01's 3.1T scratch; point `CARGO_TARGET_DIR` there if the
repo's incremental cache matters.

Do NOT offload: quick `cargo check` (<1 min), small single-crate tests,
anything needing GPU, or anything with interactive prompts. Lean/lake
work is the exception that MUST offload: it is banned on this
workstation (the janitor kills lean processes on sight) — run
`nix develop -c lake build` on hosting01 instead. The R730
also hosts PVE VMs (docker01 tenant-prod is on it) — do not run
memory-heavy (>8G) builds there without checking `free -g` first.
