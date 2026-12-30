# CachyOS / Arch Multi-Device Dotfiles

Personal infrastructure-as-code for a multi-device Arch/CachyOS/WSL environment. Managed by **[chezmoi](https://www.chezmoi.io/) (user-space configs) and **[Ansible](https://www.ansible.com/)** (system provisioning).

## Quick Reference

| Command | What It Does |
|--------|--------------|
| `sys-sync` | Full sync with pre-sync snapshot + smoke tests + logging. |
| `sys-sync --dry-run` | Preview changes without applying (ansible --check + chezmoi diff). |
| `sys-check` | Smoke tests: services, kernel, MSI EC, locale, SSH, theme, Docker. |
| `save` | Captures dotfile changes, commits, pushes to GitHub. |
| `bootstrap.sh` | Full system bootstrap from scratch. Run with `sudo`. |
| `vault-init.sh` | Initialize HashiCorp Vault (run once). |
| `vault-store.sh` | Store secrets in Vault from system. |
| `sys-monitor start/stop/status` | Start/stop monitoring services on demand. |
| `nix develop` | Enter reproducible dev shell (requires flake.nix in project). |
| `mic-lock [on/off/set %]` | Mic auto-adjust protection - AGC apps blocked, mixers work. |
| *TrueNAS monitoring* | Retired copy of an early stack. Canonical: `SimpleInfrastructureStack` `stacks/monitoring` (see [`truenas/README.md`](truenas/README.md)). |
| `use flake` | Auto dev-shell: `.envrc` with `use flake` in any project → toolchain loads on `cd` (nix-direnv caches). |

## Supported Hosts

| Hostname | Machine | OS | Layers Loaded |
|----------|--------|----|---------------|
| `wyattdeskacercachy` | Acer Desktop | CachyOS | common → arch_native → cachyos → host |
| `msi-z16` | MSI Creator Z16 Laptop | CachyOS | common → arch_native → cachyos → host |
| `msi-ge66` | MSI GE66 Raider Laptop | CachyOS | common → arch_native → cachyos → host |
| `wsl-dev` | WSL2 Development | WSL (Arch) | common → host |

## Architecture

```text
chezmoi/                          # Repo root (~/.local/share/chezmoi)
├── ansible/                      # System provisioning (run as root via bootstrap.sh)
│   ├── local.yml               # Main playbook (~630 lines, 17 sections)
│   ├── ansible.cfg            # Ansible settings
│   ├── files/                  # Static files deployed by Ansible
│   │   └── portainer-compose.yml
│   ├── templates/             # Jinja2 templates for system configs
│   │   ├── 99-hft-tuning.conf.j2    → /etc/sysctl.d/       (sysctl tuning)
│   │   ├── 99-hft-kernel.conf      → /etc/limine-entry-tool.d/ (kernel params)
│   │   ├── 99-perf-limits.conf     → /etc/security/limits.d/ (fd limits)
│   │   ├── cpupower.conf.j2         → /etc/default/cpupower-service.conf (CPU governor)
│   │   └── 60-nvme-scheduler.rules → /etc/udev/rules.d/      (NVMe scheduler)
│   └── host_vars/              # Variable layers (merged at runtime)
│       ├── common.yml           # ALL systems (WSL + Native)
│       ├── arch_native.yml      # All bare-metal Linux (Arch + CachyOS)
│       ├── arch_only.yml       # Vanilla Arch only (conflicts with CachyOS)
│       ├── cachyos.yml         # CachyOS-specific additions
│       ├── msi-z16.yml         # MSI Creator Z16 laptop overrides
│       ├── msi-ge66.yml        # MSI GE66 Raider laptop overrides
│       ├── wyattdeskacercachy.yml  # Acer desktop overrides
│       └── wsl-dev.yml        # WSL overrides
│
├── scripts/                     # Management scripts
│   ├── bootstrap.sh            # Full system bootstrap (sudo wrapper for ansible)
│   ├── sys-sync               # Pull + provision + apply + KDE reload
│   └── sys-save               # Capture changes + commit + push
│
├── private_dot_config/          # User-space configs (deployed by chezmoi)
│   ├── fish/                  # Shell (primary)
│   │   ├── config.fish
│   │   └── functions/__ghq_fzf_repo.fish
│   ├── kitty/                 # Terminal
│   │   └── kitty.conf.tmpl
│   ├── nvim/                  # Editor (modular lua/ architecture)
│   │   ├── init.lua            # Entry: lazy.nvim bootstrap + require options/autocmds
│   │   └── lua/
│   │       ├── options.lua     # Settings, keymaps, diagnostic keymaps
│   │       ├── autocmds.lua    # Yank highlight, cursorline, resize, q-to-close
│   │       └── plugins/        # 36 lazy.nvim plugins
│   │           ├── lsp.lua     # LSP: clangd, rust-analyzer, lean4, pyright, gopls, lua_ls, +5
│   │           ├── cmp.lua     # Completion: nvim-cmp + LuaSnip + lspkind
│   │           ├── dap.lua     # Debug: gdb (C/C++), rust, python, go/delve
│   │           ├── conform.lua # Format-on-save: 14 formatters
│   │           ├── treesitter.lua  # Syntax + textobjects
│   │           ├── telescope.lua   # Fuzzy finder + LSP integration
│   │           └── ...          # colorscheme, gitsigns, which-key, lean, utils
│   ├── starship.toml          # Prompt
│   ├── gitconfig.tmpl         # Git credentials (templated per-host)
│   ├── editorconfig           # Cross-editor formatting
│   ├── clangd/config.yaml    # C/C++ LSP settings
│   ├── gdb/gdbinit            # Debugger config
│   ├── direnv/direnv.toml.tmpl  # Environment manager
│   ├── MangoHud/             # Gaming performance overlay
│   ├── retroarch/retroarch.cfg # Emulation frontend
│   ├── heroic/config.json.tmpl  # Epic/GOG launcher
│   ├── lutris/system.yml.tmpl   # Game launcher
│   ├── protonvpn/README.md.tmpl # VPN preference reference (templated)
│   ├── ssh/config.tmpl          # SSH: ControlMaster, TrueNAS/Forgejo/GitHub hosts
│   ├── electron-flags.conf.tmpl, element-desktop-flags.conf.tmpl,
│   ├── signal-desktop-flags.conf.tmpl, whatsapp-for-linux-flags.conf.tmpl  # Wayland
│
├── .chezmoidata/defaults.toml  # Chezmoi template variables
├── .chezmoiignore.tmpl       # Platform-conditional exclusions
├── .gitignore                # Git ignore rules
└── dot_editorconfig          # Cross-editor formatting rules
```text

## Variable Loading Order

The playbook loads host variables in this order. Later layers override earlier ones:

```text
common.yml ─────┐
arch_native.yml ───┤
cachyos.yml ─────┤  Merged package/service/config lists
arch_only.yml ───┤
<hostname>.yml ───┘
```text

- **WSL:** Loads `common.yml` + `<hostname>.yml` only. All native/cachyos/arch-only layers skipped.
- **CachyOS native:** Loads `common.yml` + `arch_native.yml` + `cachyos.yml` + `<hostname>.yml`. Arch-only layer skipped.
- **Arch native:** Loads `common.yml` + `arch_native.yml` + `arch_only.yml` + `<hostname>.yml`. CachyOS layer skipped.

Detection is automatic: WSL via kernel string, CachyOS via `ID=cachyos` in `/etc/os-release`.

## Playbook Sections

The playbook (`local.yml`) runs in this order:

| Section | What | Conditional |
|--------|------|-----------|
| 1. Environment Detection | Identify WSL, CachyOS, hostname | Always |
| 2. Variable Loading | Merge 4 layers of host_vars | All layers |
| 3. Auto-Update Timer | systemd timer for daily `sys-sync` | Native only |
| 4. Privilege & Updates | sudoers, pacman update, AUR upgrade | Always |
| 5. Package Installation | Merge all layer package lists, install | All layers |
| 6. Management Scripts | Ensure scripts are executable | Always |
| 7. Toolchains | Rust (rustup), Lean 4 (elan), Nix (multi-user) | All/Nix |
| 8. Directory Structure | Create `~/dev/` and `~/personal_structure` | Always |
| 9. Hardware Fixes | MSI audio fix (msi-z16 only) | Per-host |
| 10. System Config | Groups, services, PipeWire audio | Native only |
| 10b. Container Infra | Portainer via docker compose | Native only |
| 11. Sysctl Tuning | VM, kernel, network performance parameters | Native only |
| 12. CPU Governor | Remove cpupower override (power-profiles-daemon manages it) | Native only |
| 13. SCX Scheduler | Enable sched_ext scheduler loader | Native only |
| 14. NVMe Scheduler | Set `none` scheduler for NVMe via udev | Native only |
| 15. Kernel Params | Deploy boot parameters (Limine on CachyOS, GRUB on Arch) | Native only |
| 16. Huge Pages | Pre-allocate 2MB huge pages (if configured per-host) | Native only |
| 17. Security Limits | File descriptor and memlock limits | Native only |

## Performance Tuning

### Kernel Boot Parameters

Per-host values defined in each `<hostname>.yml` file. CachyOS uses Limine drop-ins (auto-updated via `limine-update`). Vanilla Arch uses GRUB (`/etc/default/grub`, auto-updated via `grub-mkconfig`).

| Host | Parameters | Purpose |
|------|-----------|---------|
| Acer Desktop (CachyOS) | `mitigations=off` | +5-30% IPC (personal box, not internet-facing) |
| MSI Laptop (Arch) | `amdgpu.ppfeaturemask=0xffffffff`, `ibt=off` | Unlock AMD GPU overclocking, disable IBT for gaming perf |

All other CachyOS defaults are optimal - no additional sysctl tuning or CPU governor overrides needed. `power-profiles-daemon` manages CPU frequency (balanced = powersave governor, allows turbo boost).

### Sysctl Tuning

The playbook deploys `/etc/sysctl.d/99-hft-tuning.conf` on every run (even if empty, to clear stale values from previous configs). Per-host values are defined in `sysctl_tuning` in each `<hostname>.yml`.

### I/O Scheduler

All NVMe devices → `none` scheduler (no-op). Managed via udev rule.

### SCX Scheduler

`sched_ext` scheduler via `scx_loader --auto` (D-Bus on-demand). Auto-selects the best scheduler based on workload. Enabled on all native hosts.

## Directory Structure

The playbook creates two directory trees:

### Development (`~/dev/`)

```text
~/dev/
├── src/          # GHQ root (all repos cloned here)
├── build/        # Build artifacts
├── sandbox/      # Experiments / spikes
├── scripts/      # Personal scripts
├── benchmarks/   # Performance benchmarks
└── docker/       # Docker compose files (Portainer, etc.)
```text

### Personal (`~/personal_structure` in host_vars)

```text
~/
├── Documents/
│   ├── work/          # Work projects
│   ├── notes/         # Notes, markdown
│   ├── pdfs/          # Papers, manuals, whitepapers
│   ├── receipts/      # Purchase records, invoices
│   └── contracts/      # Legal, employment, NDAs
├── Media/
│   ├── Movies/        # Films
│   ├── TV/            # TV series
│   ├── Anime/         # Anime series
│   ├── Music/         # Music library
│   ├── Audiobooks/    # Audiobooks
│   └── Podcasts/      # Podcast downloads
├── Library/
│   ├── Books/         # Calibre library
│   ├── Papers/        # Zotero storage
│   └── Audiobooks/    # Calibre audiobooks
├── Games/
│   ├── Steam/         # → symlink to ~/.local/share/Steam
│   ├── heroic/        # Epic + GOG (Heroic launcher)
│   ├── lutris/        # Lutris games
│   ├── Emulation/     # ROMs, BIOS files
│   │   └── Saves/
│   ├── Saves/         # PC game save backups
│   ├── Mods/          # Mod archives
│   └── Screenshots/    # In-game screenshots
├── Downloads/
├── Screenshots/
├── Recordings/
└── Inbox/              # Temporary landing zone
```text

## Gaming Stack

| Launcher | Install Path | Config |
|----------|-------------|--------|
| Steam | `~/Games/Steam/` (symlink to `~/.local/share/Steam/`) | Built-in |
| Heroic (Epic + GOG) | `~/Games/heroic/` | `~/.config/heroic/config.json.tmpl` |
| Lutris | `~/Games/lutris/` | `~/.config/lutris/system.yml.tmpl` |
| RetroArch | `~/Games/Emulation/` | `~/.config/retroarch/retroarch.cfg` |
| MangoHud | Overlay (all games) | `~/.config/MangoHud/MangoHud.conf.tmpl` |
| Prism Launcher (Minecraft) | `prismlauncher` | `~/.config/PrismLauncher/prismlauncher.cfg` (managed) |

**How to install a game:** Open the appropriate launcher → install. The game lands in the correct directory automatically. No manual path configuration needed.

## Minecraft Optimization (Prism Launcher)

Global settings are **managed by chezmoi** - GUI edits to `prismlauncher.cfg` are overwritten on every `sys-sync` (anti-drift, same as KDE configs). Per-instance settings remain free.

**Declared in config:**

| Setting | Value | Why |
|---------|-------|-----|
| Memory | 2048–8192 MiB | Modded sweet spot on 32GB host; >12GB slows ZGC |
| JVM flags | Generational ZGC + LargePages + AlwaysPreTouch | Near-zero GC pauses; THP `[always]` → 2MB pages cut TLB misses |
| Wrapper | `PIPEWIRE_LATENCY="128/48000" gamemoderun mangohud` | CPU governor switch, FPS overlay, no audio crackling |
| GLFW | Native Wayland (`/usr/lib/libglfw.so`) | Kills XWayland input lag |
| Java | GraalVM 25 (`jdk25-graalvm-bin`) or OpenJDK 25 - MC 26.x; OpenJDK 21 for older instances | GraalVM JIT = higher throughput |

**Fabric instance setup (one-time, via Prism GUI):**

1. Add Instance → Vanilla (latest release) → Fabric loader
2. Edit Instance → Mods → Download Mods → install from the table below
3. Instance Settings → Java: select **GraalVM 25** (MC 26.x) or OpenJDK 21 (older instances)

**Performance mod stack:**

| Mod | Purpose |
| :--- | :--- |
| **Sodium** | Rendering engine overhaul (beats OptiFine) |
| **Iris Shaders** | Shaders with near-zero overhead on Sodium |
| **Nvidium** | *(RTX only)* Hardware mesh shaders → 500–1000+ FPS |
| **Lithium** | Physics/tick/chunk-load optimizations |
| **FerriteCore** | Halves RAM consumption |
| **ModernFix** | Memory leak fixes, faster world loading |
| **ImmediatelyFast** | HUD/text/entity UI batching |
| **Entity Culling** | Skips entities hidden behind walls |
| **C2ME** | Multi-core chunk generation |
| **Krypton** | Network stack optimization |
| **Dynamic FPS** | 1–5 FPS when window unfocused |

**Visuals & server play:**

| Mod | Purpose |
| :--- | :--- |
| **Bobby** | Renders beyond server render-distance lock (e.g. 32 chunks) |
| **Sodium Extra + Reese's Sodium Options** | OptiFine-style toggles (animations, particles, clouds) |
| **Enhanced Block Entities** | Chests/signs/bells as fast baked models |
| **More Culling** | Extends culling to rain, block faces, dropped items |
| **Sound Physics Remastered** | Realistic reverb + acoustic occlusion (client-side) |
| **Dynamic Crosshair + 3D Skin Layers** | Aesthetic, zero perf cost |

**Hybrid-GPU laptops only** (env vars in Prism → Settings → Environment; N/A on NVIDIA desktops):

| Variable | Value | Purpose |
|---|---|---|
| `__GL_THREADED_OPTIMIZATIONS` | `1` | Multi-threaded OpenGL dispatch (NVIDIA) |
| `MESA_VK_DEVICE_SELECT` | `pci:xxxx:xx` | Force dGPU on AMD/Intel hybrid |
| `SDL_VIDEODRIVER` | `wayland,x11` | SDL tools default to Wayland |

**Verify sched priority (while MC running):** `ananicy-cpp status` - `java` should be categorized under games with elevated CPU/IO priority.

**Verify setup:**

```bash
pacman -Q prismlauncher jdk21-graalvm-bin jdk21-openjdk gamemode mangohud
grep -E "MaxMemAlloc|JvmArgs" ~/.config/PrismLauncher/prismlauncher.cfg
```text

## Library & Reference Stack

| Tool | Data Path | Config |
|------|-----------|--------|
| Calibre | `~/Library/Books/` | First launch: `books` → set library path |
| Zotero | `~/Library/Papers/` | First launch: `zotero` → set data directory |
| OCIS | Syncs to `ocis.wyattau.com` | `~/.config/ownCloud/owncloud.cfg` (runtime - not managed by chezmoi) |

**How to add a book:** Drop PDF → `books` → add to Calibre → OCIS syncs to server.
**How to add a paper:** Download PDF → `zotero` → import → OCIS syncs to server.

## Docker & Containers

- **Docker** + **docker compose v2** installed via `common_packages` (all hosts).
- **Portainer** deployed as container at `~/dev/docker/portainer-compose.yml`.
- Access: `<https://localhost:9443>` after first `sys-sync`.
- Additional compose files go in `~/dev/docker/`.

## Container Infrastructure

| Service | File | Access |
|---------|------|--------|
| Portainer | `~/dev/docker/portainer-compose.yml` | `<https://localhost:9443>` |

## Toolchains

| Tool | Install Method | First-Run Detection |
|------|--------------|---------------------|
| Rust | `rustup default stable` | `~/.cargo/bin/cargo` exists |
| Lean 4 | `elan-init.sh -y` | `~/.elan/bin/lean` exists |
| Nix | Official multi-user installer | `/nix/store` exists |

All three are installed by the playbook as the actual user (not root), with idempotency guards - they only install once.

## OpenCode Toolchain

Portable AI-coding setup: the OpenCode binary plus 22 MCP servers (18 enabled + 4 project-gated), identical on every host (WSL included). The binary and MCP backends are installed by the `opencode` ansible role; all config lives in chezmoi.

### MCP Servers (`~/.config/opencode/opencode.jsonc`)

| Server | Type | Backing | Purpose |
|--------|------|---------|---------|
| `context7` | remote | - | Library/framework docs lookup |
| `github` | local | `github-mcp-server stdio` (official binary, role-installed) | Repos, PRs, issues, Actions, code scanning - token from `gh auth token` at spawn time |
| `fetch` | local | `uvx` | Web page → markdown |
| `sequential-thinking` | local | `bunx` | Structured multi-step reasoning |
| `memory` | local | `bunx` | Persistent cross-session knowledge graph (`~/.local/share/opencode/memory.json`) |
| `git` | local | `uvx` | Git operations |
| `dbhub` | local | `bunx` (bytebase) | **Disabled globally** - per-project DB gateway: SQLite/PG/MySQL/Oracle, read-only guardrails, 2 tools |
| `redis` | local | `uvx` (official redis/mcp-redis) | **Disabled globally** - per-project Redis: 53 tools (data ops, JSON, vector search); point `--url` at the project's Redis |
| `terraform` | local | docker (`hashicorp/terraform-mcp-server:1.3.0`) | Registry lookups: providers, modules, policies |
| `playwright` | local | `bunx` | Browser automation (Chromium in `~/.cache/ms-playwright`) |
| `radare2` | local | `r2pm -r r2mcp` | Binary analysis, decompile, ESIL emulation - sandboxed to `~/dev` (`-s`, single dir) |
| `ghidra` | local | `ghidra-mcp` (uv tool) | Deep RE - requires Ghidra running with the program open |
| `codebase-memory` | local | `codebase-memory-mcp` (AUR) | Tree-sitter knowledge graph: search_graph/get_architecture replace grep/read cycles |
| `reversecore` | local | `reversecore-mcp` (uv tool, py3.12) | RE/malware toolkit - r2 sessions, YARA, CAPA, LIEF, IOC extraction; sandboxed to `~/dev/sandbox` |
| `lean-lsp` | local | `uvx` (lean-lsp-mcp) | Lean 4 LSP bridge for clawdius proofs: goal states, live diagnostics, multi-attempt tactics, loogle/leansearch |
| `time` | local | `uvx` (reference) | Current/converted time, timezones |
| `sentry` | remote | `mcp.sentry.dev/mcp` (OAuth `/mcps`) | Error tracking, issue triage |
| `linear` | remote | `mcp.linear.app/mcp` (OAuth `/mcps`) | Issues, projects, cycles - note: `/sse` path is dead, use `/mcp` |
| `firecrawl` | local | `bunx` | Web crawl/extract/JS render - key: `~/.config/opencode/keys/firecrawl` |
| `exa` | local | `bunx` | Neural web search - key: `~/.config/opencode/keys/exa` |
| `forgejo` | local | `bunx` | Self-hosted forge (git.wyattau.com): repos/issues/PRs/files/CI - 54 tools, safe-write surface; token: `~/.config/opencode/keys/forgejo` |
| `osint` | local | `bunx` | 37 OSINT tools / 12 sources (DNS, WHOIS, crt.sh, Wayback, BGP, Shodan*, VT*) - 21 keyless; *need key files |
| `virustotal` | remote | `ai.virustotal.com/mcp` (OAuth `/mcps`) | Official VT threat intel: files, URLs, domains, IPs |
| `shodan` | local | `bunx` | **Disabled** - needs `SHODAN_API_KEY` (`~/.config/opencode/keys/shodan`) |
| `filesystem` | local | `bunx` | Read/write/search files - sandboxed to `~/dev` |

Servers are gated by `[opencode.mcp]` flags in `.chezmoidata/defaults.toml`; disable per host in `~/.config/chezmoi/chezmoi.toml`:

```toml
[data.opencode.mcp]
playwright = false   # example: skip browser automation on a small VM
```text

### Skills, Agents, Commands

| Path (global) | ID | Purpose |
|---------------|----|---------|
| `skills/re-toolchain/SKILL.md` | `re-toolchain` | Auto-discovered RE workflow: triage with r2 → escalate to Ghidra, emulate-don't-execute rules |
| `agents/re.md` | `re` | Sandboxed RE subagent - MCP tools only; shell/edit/web denied |
| `commands/re-triage.md` | `/re-triage <path> [theme]` | Background static triage of a binary, report in fixed format |

### Update Policy (`ansible/roles/opencode`)

| Component | Mechanism |
|-----------|-----------|
| OpenCode binary | installs once; set `opencode_self_update: true` (host_vars) to re-run installer every sync |
| r2mcp | installs once (source build); `opencode_r2mcp_update: true` forces rebuild |
| GhidraMCP | **auto** - re-downloads + reinstalls when the upstream release tag changes (`.resolved-tag` marker); pin with `ghidramcp_plugin_url` |
| Playwright Chromium | installs once (`~/.cache/ms-playwright` guard) |
| Terraform MCP image | pinned tag in role defaults; bump `opencode_terraform_mcp_image` |

The role ends with an `assert` verification block, and `sys-check` validates the whole stack hourly (binary, JSONC config parse, backends, extension, browser cache, docker image) with Telegram alerting on failure.

### One-Time Manual Steps (per machine)

1. `gh auth login` - the GitHub MCP server reads its token from the gh
   keyring at spawn time (`gh auth token`), so no secret lives in dotfiles
   and gh's own rotation rules apply. Needs scopes `repo`, `workflow`,
   `read:org` (`gh auth refresh -s workflow,read:org`).
2. Ghidra → File → Configure → Developer → enable `GhidraMCPPlugin`.
   (Extension compatibility with the Arch Ghidra package is verified
   headlessly: the 12.1.4-built extension imports and analyzes cleanly
   under Ghidra 12.1.2 with zero load errors.)

## VPN (ProtonVPN)

ProtonVPN is installed on all native Linux hosts (excluded on WSL). The stack includes:

| Component | Package | Source | Purpose |
|-----------|---------|--------|---------|
| CLI | `proton-vpn-cli` | Official repos | Core VPN control (connect, disconnect, server lists) |
| Daemon | `proton-vpn-daemon` | Official repos | System service, manages split tunneling |
| GUI | `proton-vpn-qt-app` | AUR | Qt frontend, KDE-native dark theme, system tray |
| Keyring | `gnome-keyring` | Official repos | Credential storage (works with KWallet) |

**Default settings** (from `.chezmoidata/defaults.toml`):

| Setting | Default | Description |
|---------|---------|-------------|
| Protocol | WireGuard | Faster, modern protocol |
| Kill Switch | On | Blocks all traffic if VPN drops |
| Split Tunneling | On | Only specified apps route through VPN (toggleable in GUI) |
| DNS | On | ProtonVPN DNS with NetShield ad-blocker |
| Auto-Connect | Off | Manual connection on launch |
| Secure Core | Off | Route through privacy-friendly countries (slower) |

**Split tunneling** is enabled by default but can be toggled off in the GUI at any time. When on, only apps you explicitly add go through the VPN - useful for keeping gaming traffic direct while routing browsers through the VPN.

### First-Run Setup

1. Open `proton_vpn_qt` from the application menu
2. Sign in with your Proton account (interactive, stored in keyring)
3. Configure split tunneling apps if desired (Settings → Split Tunneling)
4. All other settings match the defaults above - adjust in the GUI as needed

### CLI Usage

```bash
protonvpn c            # Connect to fastest server
protonvpn c -p wireguard  # Connect with specific protocol
protonvpn c US         # Connect to specific country
protonvpn d            # Disconnect
protonvpn s            # Show status
```text

### Per-Host VPN Overrides

Add to `~/.config/chezmoi/chezmoi.toml` on any machine:

```toml
vpn_protocol = "openvpn"
vpn_split_tunneling = false
```text

## Shell Setup

**Primary shell:** Fish (`~/.config/fish/config.fish`)

Key bindings:
- `Ctrl+G` - Fuzzy-find a GHQ repo and `cd` into it

Key aliases:
| Alias | Command |
|-------|---------|
| `update` / `sys-sync` | Full system sync |
| `save` | Commit and push dotfile changes |
| `books` | Open Calibre with correct library |
| `zotero` | Open Zotero |
| `heroic` | Open Heroic Games Launcher |
| `lutris` | Open Lutris |
| `dc` | `docker compose` |
| `dps` | `docker ps` |
| `repo` | GHQ fuzzy repo finder |

## Platform Differences (WSL vs Native)

| Feature | Native (Arch/CachyOS) | WSL |
|--------|--------------------------|-----|
| Kernel params | Managed (Limine on CachyOS, GRUB on Arch) | Windows controls kernel |
| Performance tuning | Kernel params, SCX scheduler | None |
| Gaming stack | Full (Steam, Heroic, Lutris, RetroArch) | None |
| Desktop configs | KDE/Plasma, MangoHud, RetroArch | Excluded via `.chezmoiignore.tmpl` |
| Docker | Full (daemon + compose + Portainer) | Full (daemon + compose) |
| VPN (ProtonVPN) | Full (CLI + GUI + daemon) | None |
| Nix | Installed (multi-user daemon) | Skipped |

## First-Time Setup (Fresh Machine)

```bash
# 1. Install Arch (or CachyOS), create user, log in

# 2. One-liner bootstrap (installs git, ansible, paru, clones repo, provisions system)
curl -sSf <https://raw.githubusercontent.com/WyattAu/cachyos_sys_dotfiles/master/scripts/bootstrap.sh> | sudo bash

# 3. Reboot (activates kernel params if any are configured for this host)
sudo reboot

# 4. Add SSH public key to GitHub and TrueNAS (if bootstrap generated a new key)
cat ~/.ssh/id_ed25519.pub

# 5. One-time app setup (post-reboot)
owncloudclient  # Connect to ocis.wyattau.com, configure sync folders
books            # Calibre → set library path to ~/Library/Books
zotero           # Set data dir to ~/Library/Papers
heroic           # Connect Epic + GOG accounts
proton_vpn_qt    # Sign in with Proton account, configure split tunneling
```text

Steps 1-2 take ~10 minutes. Step 3-4 are one-time. Step 5 takes ~15 minutes. After that, the system is fully configured.

**What the bootstrap does automatically:**
- Installs `git`, `ansible`, `base-devel` (if missing)
- Installs `paru` AUR helper from source (if missing)
- Clones this repo to `~/.local/share/chezmoi/` (if missing)
- Generates an ed25519 SSH key (if missing)
- Installs Ansible collections (`community.general`, `kewlfft.aur`, `community.docker`)
- Runs the full playbook (packages, toolchains, directories, configs, services, containers)
- Applies all chezmoi dotfiles (shell, editor, terminal, gaming, desktop configs)

## Daily Operations

```bash
sys-sync    # Pull changes, reinstall packages, apply configs, reload KDE
save        # Capture dotfile changes, commit, push to GitHub
```text

`sys-sync` runs automatically via systemd timer: 15 minutes after boot, then daily.

## Adding New Content

| Content | Action | Location |
|---------|--------|----------|
| New game | Open launcher → install | Launcher manages path |
| New book | Drop PDF → `books` → add to Calibre | `~/Library/Books/` |
| New paper | Download PDF → `zotero` → import | `~/Library/Papers/` |
| New ROM | Drop in `~/Games/Emulation/` | RetroArch finds it |
| New movie | Drop in `~/Media/Movies/` | OCIS syncs |
| New app (CLI) | Add to `common_packages` or `native_packages` → `sys-sync` | System package |
| New app (GUI) | Add to `native_aur_pkgs` → `sys-sync` | AUR package |
| New app (system) | Add to `native_packages` → `sys-sync` | System package |
| VPN settings | Edit `.chezmoidata/defaults.toml` → `chezmoi apply` | `~/.config/protonvpn/` |
| New host | Create `<hostname>.yml` in `host_vars/` → `sys-sync` | Host vars |
| New sysctl | Add to `sysctl_tuning` in host vars → `sys-sync` | `/etc/sysctl.d/` |
| New boot param | Add to `kernel_params` in host vars → `sys-sync` (GRUB updates automatically) | `/etc/default/grub` or `/boot/limine.conf` |

## Adding a New Machine

```bash
# 1. Install Arch (or CachyOS), create user, log in
# 2. curl -sSf <https://raw.githubusercontent.com/WyattAu/cachyos_sys_dotfiles/master/scripts/bootstrap.sh> | sudo bash
# 3. Reboot. Done - everything provisioned automatically.
```text

If the new machine needs custom hardware or tuning, create a new `<hostname>.yml` in `ansible/host_vars/` and set the hostname (`hostnamectl set-hostname <name>`) before running the bootstrap.

## Disaster Recovery

### Backup Locations

| Data | Location | Access |
|------|----------|--------|
| **Dotfiles (source)** | GitHub `WyattAu/cachyos_sys_dotfiles` | `git clone` |
| **System snapshots** | Snapper (Btrfs, timeline daily) | `snapper -c root list` |
| **User data** | TrueNAS via pika-backup (`/mnt/truebackup`) | NFS mount |
| **Cloud sync** | OCIS (`ocis.wyattau.com`) | ownCloud client |

### Recovery Steps (Disk Failure)

1. Install CachyOS/Arch, create user, log in
2. Run bootstrap: `curl -sSf <https://raw.githubusercontent.com/WyattAu/cachyos_sys_dotfiles/master/scripts/bootstrap.sh> | sudo bash`
3. Reboot
4. Run `sys-sync` to apply all configs
5. Mount TrueNAS: `sudo mount -t nfs 192.168.0.110:/mnt/pool_HDD_x2/wyattdesk-backups /mnt/truebackup`
6. Configure apps (one-time): owncloudclient, books, zotero, heroic, proton_vpn_qt

### Rollback (Bad Config)

```bash
# List snapshots
sudo snapper -c root list

# Rollback to a snapshot
sudo snapper -c root rollback <number>

# Or manually restore a specific file from git
cd ~/.local/share/chezmoi
git log --oneline -5  # find the good commit
git checkout <commit> -- <file>
chezmoi apply --force
```text

### Secrets Recovery (Vault)

Vault data lives in `/opt/vault/data`; the unseal key + root token live in
`~/.vault-secrets/` (never committed). `vault-backup.sh` mirrors recovery
material to `~/Library/Vault/`, which pika-backup carries to TrueNAS.

**Recovery procedure after disk loss:**

1. Reinstall + bootstrap as usual, then: `sudo pacman -S vault`
**Restore two things from backup:** `/opt/vault/data/` (system backup /
snapper archives) and `~/Library/Vault/` (pika-backup / TrueNAS).

**Unseal:**

```bash
sudo systemctl start vault
export VAULT_ADDR=<http://127.0.0.1:8200>
vault operator unseal "$(cat ~/Library/Vault/unseal.key)"
export VAULT_TOKEN="$(cat ~/Library/Vault/token)"
vault kv list secret/   # verify
```text

**Restore secrets to disk if needed**, e.g. SSH key:
`vault kv get -field=private_key secret/ssh/ed25519 > ~/.ssh/id_ed25519 && chmod 600 ~/.ssh/id_ed25519`

**Higher-assurance option:** also record the unseal key in a password manager
or on paper. Without it (and without the backup), Vault contents are
cryptographically unrecoverable.

### Storing New Secrets

```bash
export VAULT_ADDR=<http://127.0.0.1:8200>
export VAULT_TOKEN="$(cat ~/.vault-secrets/token)"
vault kv put secret/ocis/credentials url=<https://ocis.wyattau.com> username=USER password=PASS
vault-store.sh      # re-captures SSH key + gh token if changed
vault-backup.sh     # refresh recovery mirror
```text

### What's Preserved vs Lost

| Preserved | Lost (must rebuild) |
|-----------|-------------------|
| All configs (chezmoi) | AUR build cache |
| System state (snapper) | Nix store |
| User data (TrueNAS/OCIS) | Docker images (re-pull) |
| Git history | Browser profiles |

## Troubleshooting

| Issue | Fix |
|-------|-----|
| `sys-sync` fails with Ansible errors | Check that `bootstrap.sh` installed required collections (`community.general`, `kewlfft.aur`, `community.docker`) |
| Performance tuning not applied after reboot | CachyOS: run `sudo limine-update` then reboot. Arch: kernel params are set via GRUB automatically. |
| `sys-sync` alias not found | The alias is defined in Fish's interactive block. Use `/home/<user>/.local/share/chezmoi/scripts/sys-sync` directly, or open a new Fish shell |
| Portainer not starting | Check `docker ps -a` - the compose file is at `~/dev/docker/portainer-compose.yml` |
| Steam games not at `~/Games/Steam/` | The symlink is created on first Fish launch. Run `fish` then check `ls ~/Games/Steam` |
| OCIS sync not working | Run `owncloudclient` → add account → `ocis.wyattau.com` → configure folder pairs |
| ProtonVPN won't connect | Ensure `gnome-keyring` is running; check `protonvpn s` for status; verify `NetworkManager` is active |

## Repository

- **Remote:** `<https://github.com/WyattAu/cachyos_sys_dotfiles.git>`
- **Branch:** `master`
- **License:** Personal (no LICENSE file - add one if publishing)
