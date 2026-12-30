# agents.slice switchover (5 minutes, one deliberate moment)

Why: while opencode serve runs inside app.slice, the fleet's memory guard
also throttles the browser. Once serve runs in agents.slice, MemoryHigh=20G
applies to agents only and oomd can target the fleet precisely.

Steps (do when no session is doing important work - this restarts serve):

1. In a terminal:  systemctl --user enable opencode-serve
2. Close every opencode session window, then stop the running serve

   (Ctrl-C in the terminal that launched it).

3. systemctl --user start opencode-serve
4. Reopen sessions - they all connect to the supervised serve.
5. Verify:

   ```bash
   systemctl --user show opencode-serve -p Slice   -> agents.slice
   systemctl --user is-active opencode-serve       -> active
   ```

Rollback: stop opencode-serve, launch `opencode serve` by hand again.
