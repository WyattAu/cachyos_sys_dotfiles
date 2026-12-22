#!/bin/bash
# mcp-probe.sh - probe every local MCP server in opencode.jsonc: spawn it,
# send initialize + tools/list, require a reply within a timeout. Catches the
# "server silently died" class (a broken MCP is invisible until an agent
# needs it mid-task). Read-only; never touches remote servers.
# Output: one line per server. Exit 1 if any local server fails.
# 2026-12-22.
set -u
CFG=${1:-$HOME/.config/opencode/opencode.jsonc}
TIMEOUT=${MCP_PROBE_TIMEOUT:-15}
fail=0

python3 - "$CFG" <<'PY' > /tmp/mcp-probe-servers.txt
import json, re, sys
text = open(sys.argv[1]).read()
out, i, instr = [], 0, False
while i < len(text):  # string-aware // and /* */ strip
    c = text[i]
    if instr:
        out.append(c)
        if c == '\\' and i + 1 < len(text): out.append(text[i+1]); i += 2; continue
        if c == '"': instr = False
        i += 1
    elif c == '"': instr = True; out.append(c); i += 1
    elif text.startswith('//', i):
        j = text.find('\n', i); i = j if j != -1 else len(text)
    elif text.startswith('/*', i):
        j = text.find('*/', i + 2); i = j + 2 if j != -1 else len(text)
    else: out.append(c); i += 1
cfg = json.loads(''.join(out))
for name, s in sorted((cfg.get('mcp') or {}).get('servers', {}).items()):
    if s.get('disabled'): continue
    cmd = s.get('command') or []
    if cmd and s.get('type', 'local') == 'local':
        print(name + '\t' + '\t'.join(cmd))
PY

while IFS=$'\t' read -r line; do
  [ -n "$line" ] || continue
  name=${line%%$'\t'*}
  argv=()
  rest=${line#*$'\t'}
  while [ -n "$rest" ]; do
    argv+=("${rest%%$'\t'*}")
    case "$rest" in *$'\t'*) rest=${rest#*$'\t'};; *) rest="";; esac
  done
  init='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"probe","version":"1"}}}'
  list='{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
  out=$(printf '%s\n%s\n' "$init" "$list" | timeout "$TIMEOUT" "${argv[@]}" 2>/dev/null | head -20)
  if echo "$out" | grep -q '"tools"'; then
    n=$(echo "$out" | grep -o '"tools"' | wc -l)
    echo "PASS $name"
  else
    echo "FAIL $name (no tools/list reply within ${TIMEOUT}s)"
    fail=1
  fi
done < /tmp/mcp-probe-servers.txt
rm -f /tmp/mcp-probe-servers.txt
exit $fail
