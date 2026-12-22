#!/bin/bash
# register-service.sh <serve-pid> [port]
# Writes the service registration file that opencode TUIs read when deciding
# whether a background service already exists:
#   ~/.local/state/opencode/service.json  {id, version, url, pid, password}
# Called as ExecStartPost from opencode-serve.service so a systemd-started
# serve is indistinguishable from a TUI-started one (2026-12-22: TUIs were
# SIGKILLing the unregistered unit serve and dropping every session).
# The password is the shared server password from ~/.config/opencode/service.json.
# ExecStopPost removes the file again (only if it still points at us).
set -eu
pid=${1:?pid}
port=${2:-49374}
dir=$HOME/.local/state/opencode
mkdir -p "$dir"
pwfile=$HOME/.config/opencode/service.json
password=""
[ -f "$pwfile" ] && password=$(python3 -c "import json;print(json.load(open('$pwfile')).get('password',''))" 2>/dev/null || true)
version=$(/home/wyatt/.opencode/bin/opencode --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)
version=${version:-unknown}
python3 - "$dir/service.json" "$pid" "$port" "$version" "$password" <<'EOF'
import json, sys, uuid
path, pid, port, version, password = sys.argv[1:6]
json.dump({"id": str(uuid.uuid4()), "version": version,
           "url": f"http://127.0.0.1:{port}", "pid": int(pid),
           "password": password}, open(path, "w"))
EOF
chmod 600 "$dir/service.json"
echo "registered serve pid $pid at $dir/service.json"
