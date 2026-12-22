#!/bin/bash
# switch-agents-slice.sh - move opencode serve into agents.slice.
# RUN FROM A PLAIN TERMINAL (Ctrl-Alt-T), NOT from inside an opencode session:
# it restarts serve, which ends every opencode session (including the one
# that asked for this). Reopen sessions afterwards - they reconnect.
set -u

echo "== before =="
for p in $(pgrep -x opencode); do
  cg=$(cat /proc/$p/cgroup 2>/dev/null | head -1)
  case "$cg" in *opencode-serve.service*) ;; *) echo "manual serve pid $p: ${cg##*/}" ;; esac
done

echo "== stopping the manually launched serve =="
for p in $(pgrep -x opencode); do
  cg=$(cat /proc/$p/cgroup 2>/dev/null | head -1)
  case "$cg" in
    *opencode-serve.service*) ;;
    *) if tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null | grep -q "serve --service"; then
         kill -TERM "$p" && echo "  stopped $p"
       fi ;;
  esac
done
sleep 3

echo "== starting the supervised unit =="
systemctl --user start opencode-serve.service
sleep 3
systemctl --user is-active opencode-serve.service
systemctl --user show opencode-serve.service -p Slice -p MainPID | head -2
echo "== now reopen your opencode sessions (they connect to the new serve) =="
echo "rollback: systemctl --user stop opencode-serve; opencode serve   (by hand, as before)"
