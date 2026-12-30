---
name: tool-call-discipline
description: Diagnose and prevent malformed tool calls (scaffold-text emission
  instead of a structured call). Use when tool calls start failing repeatedly
  mid-session, when output contains stray markup scaffolds, or when setting up
  long sessions that will make many sequential calls.
---

# Tool-call discipline

Failure signature seen on a long live session (2026-12-21/22): instead of a
structured tool call, the assistant emitted a text scaffold resembling chat
special tokens (`<|...|>` fragments plus `invoke`/`calls` words), repeatedly,
always for the same tool (`shell`), always mid-task.

## Root cause (observed)

1. The call was generated from a prose sentence ("Now the real work: ...")

   instead of from the exact tool signature. Prose-to-call continuation is
   where the scaffold form leaks in.

2. Once one malformed block is in recent context, it is the highest-probability

   continuation for the next call: the failure compounds within a turn.

3. Long chained mega-commands (multi-step shell scripts) raise the odds: the

   more structure the call carries, the more likely a scaffold slips in.

## Rules

1. Emit only the structured call: tool name plus JSON arguments. Never write

   call markup as visible text.

2. **STOP RULE**: if your output would begin with `<|`, discard it and

   regenerate. That prefix never appears in a valid call in this harness.

3. Arguments first, then the call: decide tool name and JSON arguments before

   writing anything.

4. Keep shell commands short and single-purpose. Multi-step work = multiple

   calls, or a script file written with the write tool and then executed.

5. After one malformed call, do not continue the pattern: reissue immediately

   with the simplest possible correct call (e.g. `pwd`) to reset, then proceed.

6. Long sessions making many sequential calls: prefer the write tool for

   content and short shell calls for execution.

## Recovery checklist (when calls keep failing)

- Reissue with the simplest correct call to reset the pattern.
- Split the intended mega-command into 2-3 short calls.
- If a write "succeeded" but the file is unchanged on re-read (btrfs flap),

  re-apply rather than re-emit blind.

- If a pre-push hook rejects a push (lease, protected branch), satisfy the

  gate; never bypass it.

## Fleet note

This skill is installed under `~/.agents/skills/tool-call-discipline/` so every
harness session loads the rule. The canonical text lives in
`WyattAu/tool-call-discipline` (repo created 2026-12-22 after the same failure
recurred across a full working day).
