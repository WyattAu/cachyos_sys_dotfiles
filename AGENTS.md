# AGENTS.md - Rules for AI agents editing this repository

This is a chezmoi + Ansible fleet repo for Arch/CachyOS/WSL machines.
Read `README.md` first for architecture. The rules below are lessons
that cost real debugging time - follow them.

## Where the truth lives

| What it holds | Path |
|---|---|
| architecture, workflows, validation ladder | `README.md` |
| hard rules and known traps | `AGENTS.md` |
| deployed system state | `ansible/local.yml` |
| executable workflows (not templates) | `scripts/` |
| pointer: canonical monitoring stack | `truenas/README.md` |
| generated pipeline status | `docs/estate-status.md` |
| fleet-wide data values | `.chezmoidata/defaults.toml` |

## Hard rules

1. **`.chezmoidata/*.toml`: tables go LAST.** In TOML, every key after a
   `[table]` header belongs to that table. A table placed mid-file
   swallows all following scalars - the `kde_*` template loss is on
   record (inc-toml-tables-swallow-scalars). After any `.chezmoidata`
   edit, run `chezmoi data | grep '<a-scalar-you-did-not-touch>'` to
   confirm it still exists.
2. **`scripts/` files are NOT templates.** They are executed straight
   from the source dir (`~/.local/share/chezmoi/scripts/`) and symlinked
   into `~/.local/bin`. `{{ }}` in them is literal text
   (inc-scripts-are-not-templates: the Telegram alert loss). No chezmoi
   data is available there.
3. **`~/.config/opencode/opencode.jsonc` must parse as JSONC, and it is the
   ONLY global opencode config.** A `run_onchange` verifier parses it on
   every `chezmoi apply`, and CI renders + parses it hermetically (root
   `flake.nix` → `nix build .#checks.x86_64-linux.opencode-config -L`).
   Run that nix check locally before pushing config changes. The file is
   native OpenCode V2 shape (`mcp.servers`, `disabled`, per-server
   `timeout {catalog, execution}`, `providers`/`settings`,
   `agents`/`permissions`). A stray hand-rolled `opencode.json` beside it
   is fleet-forbidden (`.json` vs `.jsonc` merge precedence is
   undocumented); `sys-check` flags it. V1-only shapes stay supported by
   upstream but must not be reintroduced here (known: flat `mcp` maps,
   `enabled`, `startup` timeouts, agent `mode`/`tools`, compaction
   `prune`). Cross-agent skills live in `dot_agents/skills` →
   `~/.agents/skills`; per-machine binaries that a server needs are gated
   OFF in that host's `~/.config/chezmoi/chezmoi.toml`
   `[data.opencode.mcp]`, never by editing the template.
4. **Test flags against the real binary, not the docs.** Examples of
   docs-vs-reality gaps already hit: r2mcp `-s` takes ONE dir (colon
   lists and repeated flags break opening); GhidraMCP v2 ships a nested
   extension zip + Python wheel, not a bridge script; Ghidra 12.x
   lowercased `application.version` in `application.properties`.
5. **Sys-check must stay green.** `scripts/sys-check` validates the
   fleet hourly and alerts via Telegram. Anything it checks (opencode
   binaries, MCP backends, Ghidra extension, playwright cache, docker
   image) is load-bearing - update the check when you change the thing.

## Workflow

- Validation ladder: `ansible-playbook --syntax-check` (ansible/) →
  `chezmoi execute-template` (templates) → `bash -n` (scripts) →
  `nix build .#checks.x86_64-linux.opencode-config -L` (config) →
  `sys-sync --dry-run` → real `sys-sync` → `sys-check` exits 0.
- Package changes go in `host_vars/` layer files (common → arch_native →
  arch_only/cachyos → hostname), never in the playbook. Official repos
  (extra) > chaotic-aur > AUR.
- Ansible user-level tasks use `become: true, become_user: "{{ user }}"`
  with `HOME: "/home/{{ user }}"` in the environment.
- The opencode role self-verifies (final `assert` block) and auto-detects
  GhidraMCP releases via redirect + expanded-assets scraping - do not
  replace that with the GitHub API (inc-gh-api-rate-limit-role-failure).
- `scripts/sys-save` runs a Nix push gate when config-relevant files
  change; prefer `sys-save` - a hand `git push` skips the gate
  (inc-sys-save-bypass).

## NEVER mass-freeze processes (2026-12-18, inc-mass-sigstop-desktop-freeze)

SIGSTOP-ing processes by nice class froze the entire desktop session
twice: on this box the legacy `-4` population is the WHOLE desktop
(terminals, apps, portals - not batch compute). Batch work is
identified by the worker binary (rustc/miri/lake…), never by nice
value. If a low-impact operation is needed (btrfs balance, compaction),
use `ionice -c3` (idle IO class) instead of freezing anything.

## Compute offloading to hosting01 (R730)

Cargo builds/test suites expected to exceed ~5 minutes: offload with
`~/.local/bin/offload-build.sh <local-repo> [command...]` (default
`cargo build --release`). It pushes the current branch, syncs
`/root/src/<name>` on hosting01 (32 threads, 39G RAM, 3.1T scratch,
rust 1.100), runs the command DETACHED there, and prints tail/scp
commands for progress and artifacts (`EXIT=n` in offload.log).
Uncommitted files stay local. hosting01 also has nightly + miri
(added 2026-12-28): the verification lane - miri/loom/property tests,
CPU-bound and machine-independent - offloads there by default. Only
timing benchmarks (they measure THIS machine's allocator/hardware)
stay local. Do NOT offload: quick `cargo check`
(<1 min), GPU work, interactive prompts; check `free -g` before >8G
builds (docker01 tenant-prod shares the R730).

**NEVER run workspace-scale jobs on the workstation** (2026-12-22, inc-workstation-batch-saturation): no `cargo test --workspace`, `cargo test --all-features`, `cargo build --workspace`, `cargo bench`, `miri`, or `loom` runs that spawn more than ~4 workers. This box has 6 cores shared by N concurrent sessions - workspace-scale jobs saturate it for hours. Before ANY cargo test/build/bench: estimate the duration. Over ~5 minutes or spawning more than ~4 workers - offload-build.sh. Single-crate targeted tests stay local.

## Known-state notes (Oct 2026)

- GhidraMCP extension (12.1.4-built) is verified compatible with Arch
  ghidra 12.1.2 via headless import; the role warns on every sync until
  versions match. Expected - do not "fix" the warning.
- The fleet has `bun` + `pnpm` + `nodejs-lts` but NO `npm`/`npx`. Use
  `bunx` for npm-packaged MCP servers.
- `wsl-dev` runs the full stack (Nix excluded); `.chezmoiignore.tmpl`
  handles the desktop-only exclusions.
