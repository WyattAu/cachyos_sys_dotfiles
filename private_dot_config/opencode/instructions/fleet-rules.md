# Fleet Rules (always in context)

- The chezmoi source is at ~/.local/share/chezmoi — edit the source, not the rendered files.
- `chezmoi apply --force` may be needed if KDE wrote to a managed file (plasmanotifyrc).
- Validation ladder: chezmoi apply --dry-run → targeted checks → full apply.
- The dev tree at ~/dev/src/github.com/WyattAu/ FLAPS (invisible windows on the btrfs).
  If a path suddenly doesn't exist, wait 30 seconds and retry. Files written during
  an invisible window may vanish — always verify after writing, and commit + push
  immediately when the tree is visible.
- All MCP server keys are in ~/.config/opencode/keys/ (0600 files, read at spawn).
- gitleaks, trivy, and the pentest toolkit are native binaries — run via shell.
- clawdius proofs: use the lean-lsp MCP server (22 tools) for fast feedback;
  lake build is the final gate only.
- mcp-doctor is the per-server diagnostic; sys-check is the hourly gate.
- Rust build artifacts go in the shared dedup target: export
  CARGO_TARGET_DIR="$HOME/.cache/cargo-target" in your shell. Do NOT commit
  per-repo `.cargo/config.toml` files carrying that absolute path: CI runners
  cannot create `/home/wyatt/.cache` and every quality job fails
  (accessctl incident 2026-11-16). NEVER point CARGO_TARGET_DIR into /tmp or
  /tmp/opencode — the 16G tmpfs fills and the janitor reaps
  /tmp/opencode/*-target dirs after 1h idle.
- `/fast` (nvme0n1p2, 931G btrfs, nofail in fstab) holds the volatile
  compute state, keeping the boot drive source-only: docker data-root
  (`/fast/docker`), ollama models, `trade-tester/data` capture
  (symlinked from the repo). Build targets live on `/fast` too:
  `~/.cache/cargo-target` resolves there, and per-project variants go
  under `/fast/cargo-target-<name>` (symlinked from `~/.cache`). The
  boot drive is source-only — a real dir ever reappearing at
  `~/.cache/cargo-target` is a regression (2026-12-14). Windows
  partitions were wiped 2026-12-08; the old steamapps library lived
  only there. Don't point NEW permanent state at the boot drive when
  `/fast` has room.
- wyattau-* skills are projections of the standards canons: they live at
  ~/.local/share/standards-dist (git pull there to refresh); build.sh --check
  fails when a pin is behind the canon (SC-11).
