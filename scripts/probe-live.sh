#!/usr/bin/env bash
# scripts/probe-live.sh — run a tum command live in tmux, capture full output to a file.
# Usage: scripts/probe-live.sh "command string with args"
# Output written to /home/z/my-project/tum/scripts/probe-out.txt
set -uo pipefail
export PATH="/home/z/.local/bin:$PATH"
cd /home/z/my-project/tum
OUT=/home/z/my-project/tum/scripts/probe-out.txt
: > "$OUT"
SOCK="probe-$$"
tmux -L "$SOCK" new-session -d -s main -x 200 -y 50
tmux -L "$SOCK" send-keys -t main "export PATH=/home/z/.local/bin:\$PATH TUM_NO_TPICK=1; cd /home/z/my-project/tum; source bin/tum" C-m
sleep 0.4
# Run the command; feed "1" on stdin for the chooser; tee output to file
tmux -L "$SOCK" send-keys -t main "{ echo 1 | $* ; } >$OUT 2>&1; echo RC=\$? >>$OUT" C-m
sleep 1.5
cat "$OUT"
tmux -L "$SOCK" kill-server 2>/dev/null
