# Estate expansion ledger

Started 2026-12-22. One row per direction; **status** is `DONE`, `EXISTS`
(already in the estate), `FIXED` (defect repaired today), `FAIL` (open
defect), `NEXT`, or `PARKED` (blocked on a decision or root access).

Rule: a row is only DONE with an evidence pointer. No claims without a
path, command, or log.

## P0 - substrate (this session)

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 1 | Fleet graph as data | DONE | `scripts/fleet-graph.sh` -> `~/.local/share/fleet/graph.json` (estate.data v1, 9 hosts, ifaces, neighbors, docker, mounts, USB, listeners) |
| 2 | One-command health pass | DONE | `scripts/estate-doctor.sh` (sys-check, mcp-doctor, gitleaks, drift, disk, docker, systemd, timers, swap, cargo-target), logs in `~/.cache/estate-doctor/` |
| 3 | Single host table | NEXT | duplicated in `fleet-graph.sh` and `host-diff.sh`; extract `fleet-hosts.tsv` and source it from both |
| 4 | Merge service catalog into graph | NEXT | `service-catalog.sh` already emits `estate.service-catalog`; graph should embed it |
| 5 | Deploy new scripts | NEXT | `sys-sync` (interactive) symlinks `scripts/` into `~/.local/bin` |

## P1 - live defects found 2026-12-22

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 6 | `auto-sys-sync.service` failing hourly | FIXED | `sys-sync` falls back to a skip message without a tty; `ansible/files/sys-sync-system-playbook` + `/etc/sudoers.d/50-sys-sync` (NOPASSWD scoped to that wrapper) deploy on the next interactive sync |
| 7 | `aileron-agent.service` failed | FIXED | `StartLimit*` moved to `[Unit]` in `harden.conf`; unit restarted and active |
| 8 | cargo-target regression check false positive | FIXED | doctor now compares backing device with `/fast` instead of the mountpoint string; PASS `bind mount of /fast (/dev/nvme0n1p2)` |
| 9 | Cargo configs with absolute target-dir | FIXED | root cause was `disk-janitor.sh` itself re-injecting the path hourly; that block is removed (environment.d owns `CARGO_TARGET_DIR`). 272 untracked clobbers pruned, `.git/info/exclude` side effects cleaned by `cargo-config-sweep.sh --prune`; count now 0 |
| 10 | `tachyon-server.service` ExecStart inside a cargo target dir | FIXED | release build (43m, `/fast/cargo-target-tachyon`) installed to `~/.local/bin/tachyon-server`; ExecStart repointed; secrets in `~/.config/tachyon/server.env` (0600) via `EnvironmentFile=`; unit active, HTTP 200 on 18080 |
| 11 | Vault uninitialized but `vault-unseal.timer` armed | FIXED | ran `vault-init.sh`: Initialized true, Sealed false, keys 0600 in `~/.vault-secrets/`; the stale failed unit needs a root `reset-failed` (timer has no next run) |
| 12 | `dnsmasq-sis.service` start-limit-hit | PARKED | exit 2 repeatedly; config `/etc/dnsmasq-sis.conf` looks valid; needs root to reset-failed and start |
| 13 | `scx_loader.service` timeout | PARKED | killed by SIGINT after timeout; needs root |
| 14 | Hourly red `drkonqi-coredump-processor@*` units | PARTIAL | mechanism: QuestHive built with `-C target-cpu=native`; codegen on hosting01 (Xeon, AVX-512) via distcc bakes `vpmaxsq` into the AVX2 probe, which SIGILLs on this i5-9400F (no AVX-512) by design, minting a coredump unit per crash. Pinned `x86-64-v3` in the Makefile and both bench scripts (`2801e937`, local, unpushed); Dockerfiles still use native (may be multi-arch). Verify after the next questhive rebuild |
| 15 | `forgejo.wyattau.com` 502/530 | NEXT | internal forgejo serves 200; the public path alternates 502/530. Likely downstream of row 19 (NAS/services trouble), not a forgejo bug |
| 16 | distcc receiver 192.168.1.191 unreachable | RESOLVED | `m710q` was down (ping + port), now back up; it flaps, so the gate should stay |
| 17 | `estate-registries build.sh --check` | FIXED? | manual run green from both the repo and `$HOME` (11 tests, 75 incidents, 87 terms); the gate's red is a flap - verify in the next sys-check |
| 18 | `context-audit` violation | FIXED | canon SKILL.md body 595 words (400-900 target) and description under the 500-char cap; `make ci` green; pushed `8e17659` (canon) and `a0e8de0` (standards-dist projection); installed copy pulled, `context-audit --adoption` now PASS (0 violations, 4 advisory warnings) |
| 19 | NAS zpool DEGRADED/FAULTED + docker layer store damaged + crash-looping containers | PARKED | needs a maintenance window on the NAS; redundancy is gone, new container creation fails. This is the biggest open risk in the fleet. SSH triage blocked: both `id_ed25519` and `id_ed25519_ferro_test` are denied by 192.168.0.110 (2026-12-23), so access itself needs repair first |
| 20 | `repo-lease` remote dispatch dropped its args | FIXED | `remote_dispatch` was called bare so the federated lease ran with no command; now forwards `"$@"` |
| 21 | `~/.agents/skills` drift | FIXED | `tool-call-discipline` and `estate-registries` copied into `dot_agents/skills` and committed locally (`dd7e7fa`); push via `sys-save` |

## P2 - analysis surfaces

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 19 | Fleet graph (hosts/services/network/storage) | DONE | P0-1 |
| 20 | USB/PCI inventory drift | NEXT | graph captures USB now; add per-boot snapshot diff |
| 21 | Network truth map | NEXT | graph has interfaces/neighbors; add tailscale status + compose networks |
| 22 | Per-host capability inventory | NEXT | generate from graph + `host-diff.sh` |
| 23 | Dependency-age ledger | NEXT | per-repo stale deps/licenses/CVEs from the dev tree |
| 24 | Power/thermal baseline | NEXT | CPU scaling MHz, temps, EC state as a diffable snapshot |
| 25 | Service topology from live state | EXISTS | `service-catalog.sh` (NAS stacks) |
| 26 | Gate inventory | EXISTS | `gate-inventory.sh` |

## P3 - pre-emptive prevention

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 27 | Predictive thresholds (trend before breach) | EXISTS | `fleet-watch.sh`: PSI pressure, crash loops, restart miners, disk canaries, NAS probe, drive-error slope |
| 28 | Disk janitor policies | EXISTS | `disk-janitor.sh` v3 (idle IO class) |
| 29 | Scrub/smart calendar | NEXT | btrfs scrub + smartd + zfs scrub into sys-check |
| 30 | Key/cert expiry radar | EXISTS? | `expiry-sweep.sh` - verify coverage |
| 31 | Backup restore drills | NEXT | actually restore from TrueNAS on a timer |
| 32 | Config drift alarm | EXISTS | `fleet-drift` skill + doctor's chezmoi drift check |
| 33 | Docker quota guardrails | NEXT | per-project limits so one container cannot fill `/fast` |
| 34 | Reboot rehearsal for stacks | NEXT | which containers come back after reboot |

## P4 - rigor & verification

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 35 | Evidence-graded gates | NEXT | gate passes only with an attached artifact |
| 36 | Property tests first for new kits | NEXT | proptest scaffold in OMNI template |
| 37 | Differential testing for migrations | NEXT | old-vs-new on a random corpus |
| 38 | Sanitizer matrix by blast radius | NEXT | T3 gets ASan/UBSan/miri automatically |
| 39 | Fuzz targets per parser | NEXT | seeded from the real corpus |
| 40 | Replay harness for hardware paths | NEXT | PCAP/RTL replay |
| 41 | Mutation testing on core crates | NEXT | measure test strength, not coverage |
| 42 | Conformance gate | EXISTS | `conformance-kit` golden files |
| 43 | Post-merge host verification | NEXT | verify sys-sync landed, not just CI green |

## P5 - performance & memory

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 44 | Per-kit benchmarks | EXISTS | `bench-hub` + benchmark-optimization-loop |
| 45 | Allocation profiling | NEXT | dhat/heaptrack on hot crates |
| 46 | Flamegraph-on-demand | NEXT | shared artifact dir for desktop + R730 captures |
| 47 | Shared compile cache | EXISTS | sccache (redis on docker01 + `/fast/sccache`), distcc fabric |
| 48 | Content-hash verification ladder | NEXT | skip unchanged template render / crate test |
| 49 | io_uring / wasm lane audit | NEXT | per `io-lanes` rules |
| 50 | Local-service latency SLOs | NEXT | p50/p95/p99 stored in the graph |
| 51 | Memory ceilings for agents | EXISTS | `MemoryMax=1G` on aileron; extend to every always-on agent |
| 52 | Swap/zram accounting | DONE | doctor reports pressure; graph captures zram detail |

## P6 - complexity, dependencies, modularization

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 53 | Dependency fan-in ranking | NEXT | extract kits duplicated by >N repos |
| 54 | Extraction lint | EXISTS | estate-registries policy EP-3 / concept-lint |
| 55 | Single-source host_vars | NEXT | generate layers from one inventory file |
| 56 | Module boundary enforcement | NEXT | deny cross-crate imports in CI |
| 57 | Vendored-tree pruning | NEXT | AUR/chaotic packages that no longer earn a slot |
| 58 | Complexity budget | NEXT | per-file caps on new code |
| 59 | Deprecation debt register | NEXT | owner + sunset date per item |

## P7 - migrations & estate usage

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 60 | Docker network consolidation | NEXT | ~20 bridges; inventory is in the graph; plan named networks per domain |
| 61 | Strangler migrations | EXISTS | `strangler-migration` skill |
| 62 | Use estate kits over local helpers | NEXT | estate-first check before new code |
| 63 | One MCP surface | NEXT | consolidate onto estate servers (aileron-agent, osint-kit, filesystem-kit) |
| 64 | rust-kit CI everywhere | NEXT | audit repos still carrying bespoke `ci.yml` |
| 65 | clawdius evolve loop | EXISTS | dispatch for slow/flaky crates |
| 66 | crawlkit on public sites | EXISTS | scheduled SEO/AEO loop |
| 67 | OMNI scaffold for new repos | EXISTS | wyattau-engineering-standards |
| 68 | Offload policy as code | EXISTS | `offload-build.sh`; next: cost estimate decides local vs hosting01 |
| 69 | Archive sweep | NEXT | dead repos out of the dev tree |

## P8 - metaprogramming & meta-level efficiency

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 70 | Spec -> tests generation | NEXT | REQ anchors become conformance tests |
| 71 | Generate host_vars from intent | NEXT | layering becomes an output, not a source |
| 72 | Codegen MCP tool signatures | NEXT | schema -> dispatch |
| 73 | Repo doctor meta-command | DONE | `estate-doctor.sh` |
| 74 | Skills as generators | NEXT | canon router emits the right skill set per task |
| 75 | Self-writing CI | NEXT | propose the next gate from the last 20 failures |
| 76 | Plan ledger automation | NEXT | every long task writes task/status/evidence/next |
| 77 | Context-budget instrumentation | EXISTS | `context_report.py`, `skill_audit.py` |

## P9 - gates & parallelization

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 78 | Gate by change class | PARTIAL | docs-only already skips; extend to crate-local vs fan-out |
| 79 | Memoize gate results | NEXT | key by inputs hash + toolchain hash |
| 80 | Merge queue with speculative testing | NEXT | parallel PRs without rebase storms |
| 81 | Lane matrix | NEXT | compile/test/audit/bench lanes concurrently |
| 82 | Nix caching for toolchains | EXISTS | flake dev shells; verify substituters |
| 83 | Worktree per agent | EXISTS | `opencode.worktree_create` |
| 84 | Batch independent probes | DONE | this session's hardware/network/repo reads |

## P10 - infrastructure reshaping

| # | Item | Status | Evidence / next |
|---|------|--------|-----------------|
| 85 | Document the workstation-as-router topology | NEXT | wlan0 uplink, enp3s0 192.168.1.1, 10.55.0.1 lab, tailscale exit node |
| 86 | Docker network consolidation | NEXT | see P7-60 |
| 87 | R730 role split | EXISTS | hosting01 = builds/hypervisor, docker01/02 tenants; check `free -g` before >8G builds |
| 88 | Tailscale as the only remote path | NEXT | retire ad-hoc port forwards |
| 89 | TrueNAS as the durable tier | EXISTS | `/fast` is cache; NAS is truth; restic target |
| 90 | Power/heat budget for builds | NEXT | schedule heavy work on the R730 |
| 91 | One secrets plane | NEXT | Vault is now initialized and unsealed; migrate keys/ entries into it deliberately |

## P11 - second batch (92-164, discussed 2026-12-22)

Status: `[x]` done, `[~]` partial/exists, `[ ]` next, `[!]` blocked.

From today's evidence:

- [ ] 92 coredump triage: group by binary/build-id, auto-file incidents
- [ ] 93 heterogeneous-fabric guard: stamp compile host + CPU features, refuse cross-CPU reuse
- [ ] 94 flap-aware gates: one delayed retry before red
- [ ] 95 gate history time series: archive each run's failures
- [!] 96 stale failed-unit reaper: needs a root helper
- [~] 97 public-endpoint canary: internal forgejo 200 vs public 530 established; automate the split probe
- [ ] 98 distcc health feed: drop dead hosts from DISTCC_HOSTS
- [ ] 99 sccache provenance: reject hits from incompatible hosts
- [ ] 100 generalized untracked-clobber detector
- [ ] 101 secrets migration map: keys/ -> Vault, one at a time

Rigor & robustness:

- [x] 102 ShellCheck/shfmt ratchet: `scripts/shell-lint.sh` + `.shellcheck-baseline` (15 known)
- [ ] 103 Bats fixture tests for the gate scripts
- [ ] 104 one estate.data conformance validator
- [ ] 105 golden schema test for fleet-graph
- [ ] 106 chaos test for timers (kill mid-run, rerun idempotent)
- [ ] 107 idempotence check: second run is a no-op
- [ ] 108 replay regression from saved gate logs
- [ ] 109 mutation-test the gates
- [ ] 110 fuzz the parsers
- [ ] 111 cross-host doctor diff

Performance & memory:

- [ ] 112 swap policy experiment (31G zram + 95G disk swap)
- [ ] 113 cgroup v2 io.weight for janitor/builds
- [ ] 114 MemoryMax audit for always-on user units
- [~] 115 sccache hit-rate dashboard (`sccache --show-stats` exists)
- [~] 116 distcc per-host stats (`distcc --show-hosts` exists)
- [ ] 117 target-dir contention measurement
- [ ] 118 btrfs mount-option audit
- [ ] 119 journal/docker log budget
- [x] 120 timer de-burst: RandomizedDelaySec added to 6 timers, applied and daemon-reloaded
- [ ] 121 boot-time budget per boot

Complexity & modularization:

- [ ] 122 split ansible/local.yml into roles
- [ ] 123 shared envelope helper library
- [ ] 124 duplicate shell-function inventory
- [ ] 125 template-debt report
- [ ] 126 script dependency graph
- [ ] 127 unused-package audit
- [ ] 128 AUR -> extra promotion review
- [ ] 129 license inventory
- [ ] 130 chezmoi ownership audit (source <-> target orphans)
- [ ] 131 dead compose project reaping

Migrations & estate:

- [ ] 132 hand-written units into chezmoi with EnvironmentFile secrets
- [ ] 133 collapse ~/.vault and ~/.vault-secrets
- [ ] 134 sys-check as a check registry with per-check codes
- [ ] 135 standardize scripts on set -uo pipefail + --json
- [ ] 136 monitoring consumes the fleet graph
- [ ] 137 Forgejo-canonical for this repo, GitHub mirror
- [ ] 138 repo-lease for every pushing script
- [ ] 139 estate.data validator in pre-commit
- [ ] 140 resolver ownership: dnsmasq-sis vs resolved vs upstream
- [ ] 141 Tailscale vs Headscale consolidation

Metaprogramming & meta-level:

- [ ] 142 capability manifest per repo
- [ ] 143 incident -> replay test synthesis
- [ ] 144 llms.txt for the dotfiles repo
- [ ] 145 skill evals (measured lift)
- [ ] 146 gate cost accounting + expiry
- [ ] 147 daily delta digest
- [ ] 148 session cost telemetry into routing
- [ ] 149 one `estate` dispatcher
- [ ] 150 generated JSON Schema for the graph

Gates & parallelization:

- [ ] 151 parallelize sys-check (4m24s, mostly serial SSH)
- [ ] 152 per-check timeout budgets
- [ ] 153 network checks from hosting01, local checks locally
- [ ] 154 short-TTL SSH probe cache
- [ ] 155 incremental doctor keyed by content hash
- [ ] 156 parallel multi-host drift via the host-diff table

Infrastructure reshaping:

- [ ] 157 firewall zone policy for the three subnets
- [ ] 158 decide the router role (forwarding + nftables, or retire 192.168.1.1)
- [ ] 159 wired-vs-wifi uplink decision
- [ ] 160 tailscale exit-node policy
- [ ] 161 move non-dev services off the workstation
- [ ] 162 PVE retention on the R730
- [ ] 163 power measurement for the 24/7 desktop
- [ ] 164 services01 resource audit

## Immediate queue

1. Trim the `contribution-standards` canon skill, rebuild the projection, bump the pin (P1-18).
2. Build/install `tachyon-server` to `~/.local/bin` with secrets in an EnvironmentFile (P1-10).
3. Root pass: reset the stale `vault-unseal` unit, retry `dnsmasq-sis` and `scx_loader` (P1-11/12/13).
4. Bring `m710q` back for distcc (P1-16).
5. Run `estate-doctor.sh` after the next interactive `sys-sync`.

## P12 - third batch (165-248, discussed 2026-12-22)

Markers: `[x]` done, `[~]` partial, `[ ]` next.

Coordination and canon:

- [ ] 165 lease-aware work queue (claim before editing)
- [ ] 166 lease telemetry (wait/hold times)
- [ ] 167 lease store health probe
- [ ] 168 orphaned lease/worktree reconciliation
- [ ] 169 projection freshness dashboard
- [ ] 170 canon dependency DAG
- [ ] 171 skill budget ratchet in CI
- [ ] 172 frontmatter lint pre-commit
- [ ] 173 PROVENANCE pins as graph data
- [ ] 174 canon restore drill

Fleet operations:

- [ ] 175 fleet task ledger
- [ ] 176 lane dashboards
- [ ] 177 replay failed fleet tasks
- [ ] 178 model routing A/B
- [ ] 179 fleet result cache
- [ ] 180 gateway canary extension
- [ ] 181 unify notification sinks
- [ ] 182 fleet worktree hygiene
- [ ] 183 fleet cost cap
- [ ] 184 lane SLOs

Memory and context:

- [ ] 185 decision snapshots at compaction
- [ ] 186 context telemetry per task class
- [ ] 187 skill load-cost dashboard
- [ ] 188 skill library GC
- [ ] 189 instruction dedup across AGENTS.md files
- [ ] 190 prompt compiler (minimal context bundle)

Verification and process:

- [ ] 191 failure-to-ledger automation
- [ ] 192 flap quarantine
- [ ] 193 deterministic environment snapshot
- [~] 194 count ratchets: doctor keeps history.tsv and prints TREND on units/coredumps/fail/drift
- [ ] 195 exit-code taxonomy
- [ ] 196 evidence store keyed by content hash
- [ ] 197 per-section timeout budgets
- [ ] 198 `prove <claim>` helper
- [ ] 199 post-fix verification queue
- [ ] 200 meta-lint the gates

Data and inventory:

- [x] 201 graph history: fleet-graph keeps the last 48 snapshots
- [ ] 202 package drift (host_vars vs pacman -Q)
- [ ] 203 port ownership map
- [ ] 204 firewall inventory vs graph
- [ ] 205 boot-critical path map
- [ ] 206 kernel parameter inventory
- [ ] 207 NVMe SMART trend
- [ ] 208 redundancy matrix (NAS/local/offsite)
- [ ] 209 MAC/serial asset inventory
- [ ] 210 IP reservation hygiene

Performance and memory:

- [ ] 211 compile-fabric attribution
- [ ] 212 target-dir GC by cost
- [ ] 213 linker benchmark
- [ ] 214 PGO pipeline
- [ ] 215 sccache invalidation audit
- [ ] 216 IO heatmap on /fast during builds
- [ ] 217 build memory high-water marks
- [ ] 218 CPU governor/EPP review
- [ ] 219 zram algorithm A/B
- [ ] 220 disk swap priority experiment

Complexity and modularization:

- [ ] 221 extract lib/estate.sh
- [ ] 222 crate name-similarity dedup
- [ ] 223 workspace consolidation candidates
- [ ] 224 shared CI template library
- [ ] 225 dead branch sweep
- [ ] 226 archive policy with status banners
- [ ] 227 churn x size hot spots
- [ ] 228 host_vars key usage report
- [ ] 229 template duplication report
- [ ] 230 script orphan detection

Meta and metaprogramming:

- [ ] 231 status pages from the ledger
- [ ] 232 skill router with hit rate
- [ ] 233 executable runbooks
- [ ] 234 runbook drift check
- [ ] 235 codegen estate.data structs
- [ ] 236 units as data
- [ ] 237 render-all-hosts ansible parse
- [ ] 238 gate cost benchmark

Infrastructure reshaping:

- [ ] 239 tailnet-first NAS access
- [ ] 240 canon repo backups
- [ ] 241 disaster-recovery runbook
- [ ] 242 wired backbone for R730/NAS traffic
- [ ] 243 10G link R730 <-> NAS
- [ ] 244 PVE autostart order
- [ ] 245 DHCP ownership for 192.168.0.0/24
- [ ] 246 IPv6 plan
- [ ] 247 Tailscale ACLs
- [ ] 248 TrueNAS services cleanup (storage-only)

## P13 - fourth batch (249-323, discussed 2026-12-22)

Markers: `[x]` done, `[~]` partial, `[ ]` next.

Long-session durability:

- [ ] 249 crash-safe tool state (resumable markers)
- [ ] 250 turn checkpoints to a scratch branch
- [ ] 251 durable background jobs as systemd-run units
- [~] 252 restart forensics: no OOM in the kernel log. `opencode.log` shows SIGTERM shutdowns (`role=cli`) and repeated "port 49374 already in use" races; `opencode-serve.service` is inactive with no journal entries. Next: identify the supervisor sending SIGTERM, and cap the per-session file watchers (they walk whole dev trees)
- [ ] 253 harness OOM watch (memory high-water per session)
- [ ] 254 resume contract: ledger row before acting
- [ ] 255 session replay index (session -> ledger -> worktree)

NAS truth and recovery:

- [ ] 256 read-only NAS mode while degraded
- [ ] 257 layer-store inventory before reinit
- [ ] 258 NAS config backup before repair
- [ ] 259 recovery USB with keys, config, runbook
- [ ] 260 ZFS health into the graph
- [ ] 261 restore throughput measurement
- [ ] 262 disk replacement runbook
- [ ] 263 copy census per canonical repo

services01 and containers:

- [ ] 264 PVE snapshot retention policy
- [ ] 265 image digest pinning
- [ ] 266 compose lint
- [ ] 267 stack dependency map
- [ ] 268 healthcheck coverage
- [ ] 269 restart policy audit
- [ ] 270 log pipeline verification
- [ ] 271 Traefik route inventory

Observability and SLOs:

- [ ] 272 SLOs with error budgets
- [ ] 273 synthetic transactions
- [ ] 274 alert path tests
- [ ] 275 dashboard generated from the graph
- [ ] 276 journal incident detector
- [ ] 277 metrics retention policy

Verification and supply chain:

- [ ] 278 gate gap analysis (sys-check vs doctor)
- [ ] 279 gate redundancy detector
- [ ] 280 gate ownership metadata
- [ ] 281 deterministic test ordering
- [ ] 282 coverage ratchet per repo
- [ ] 283 reproducible builds compared bit for bit
- [ ] 284 aggregated cargo audit/deny
- [ ] 285 unsafe budget ratchet
- [ ] 286 unwrap/expect audit
- [ ] 287 error-message lint

Performance:

- [ ] 288 build time per crate
- [ ] 289 incremental vs clean benchmark
- [ ] 290 page-cache hit rate during tests
- [ ] 291 governor pinning during benchmarks
- [ ] 292 bench noise reduction
- [ ] 293 RSS soak for long-running agents
- [ ] 294 startup time budget
- [ ] 295 binary size budget

Dependency hygiene:

- [ ] 296 maintenance score across the dev tree
- [ ] 297 duplicate crate versions
- [ ] 298 yanked/unmaintained detector
- [ ] 299 feature bloat audit
- [ ] 300 MSRV policy
- [ ] 301 workspace dependency unification
- [ ] 302 dead dependency detection (udeps)

Meta and efficiency:

- [ ] 303 task templates for recurring session shapes
- [ ] 304 context pruning by content hash
- [ ] 305 tool-level token attribution
- [ ] 306 standard agent handoff format
- [ ] 307 subagent fan-out budget
- [ ] 308 tool latency budget with progress files
- [ ] 309 self-critique checklist before delivery

Gate orchestration:

- [ ] 310 fast/slow gate split
- [ ] 311 pre-warmed SSH ControlMasters
- [ ] 312 run gates on m710q/hosting01
- [ ] 313 aggregate timers into one target
- [ ] 314 flock between timers sharing files
- [ ] 315 timeout escalation policy

Network and infrastructure:

- [ ] 316 mDNS/avahi policy
- [ ] 317 Wi-Fi power-save audit
- [ ] 318 Wake-on-LAN for m710q
- [ ] 319 R730 fan curve
- [ ] 320 link error counters on enp3s0
- [ ] 321 router services inventory on 192.168.1.1
- [ ] 322 IoT segmentation
- [ ] 323 Tailscale subnet-router config as code
