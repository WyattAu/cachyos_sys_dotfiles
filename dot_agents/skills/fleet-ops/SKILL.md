---
name: fleet-ops
description: Operate the clawdius fleet from the CLI or Telegram - dispatch opencode work tasks, collect/publish results, read session logs, and manage the gateway. Use when dispatching work, checking lanes/queues, collecting finished tasks, debugging a fleet task, or restarting/health-checking the Telegram gateway.
---

# Fleet ops

## Dispatch

```bash
clawdius fleet work <repo> <slug> --model zai-coding-plan/glm-5.3-flash --timeout-secs 3600 -- '<prompt>'
```text

Rules learned the hard way (each cost a lost or wasted run):

- **Flags BEFORE `--`** - trailing args after the separator are prompt text.
- **`--timeout-secs 3600`** for real tasks - a 36-crate repo cold-start + test

  cycle does not fit in the 900s default.

- **Live credentials required** - the spawned opencode uses the default model

  unless `--model` names an authed one (the OpenCode Console key expires).

- **The prompt must say: commit when done** - the collector discards

  uncommitted worktrees (a whole two-sigma analysis was lost this way).

- **Run dispatches detached** (`setsid nohup ... &`) - a server restart kills

  foreground waits but not detached workers.

## Inspect

```bash
clawdius fleet sessions   # finished tasks: slug, ok, secs, session id
clawdius fleet log <slug> # last assistant message from the session log
```text

Session logs live in `<repo>/.fleet-sessions/` (gitignored runtime state).

## Telegram gateway

- Bot: `@Clawdius_fleet_bot`; service `clawdius-gateway` (systemd --user).
- Health: `ss -tn state established | grep 149.154` (a Telegram socket).
- The watchdog timer restarts it ONLY when the adapter is dead - never

  while it is waiting out a rate limit (check the journal first).

- Binary MUST be built with `--features telegram` or the adapter is skipped

  silently.

## Debug order

1. `fleet sessions` / `fleet log <slug>` - what the worker did
2. the `.fleet-worktrees/<slug>` diff - what it produced
3. the dispatch log - the opencode JSONL stream
4. if the worktree is empty: did the worker commit? (the collector needs a commit)
