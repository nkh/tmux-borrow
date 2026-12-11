#!/usr/bin/env bash
# scripts/repro2.sh — reproduce the user's scenario, running tum directly (no
# send-keys), capturing stdout+stderr+rc and @tum-* state after every command.
set -uo pipefail
export PATH="/home/z/.local/bin:$PATH"
cd /home/z/my-project/tum
XDG_CONFIG_HOME=/tmp/tum-repro2-$$ ; export XDG_CONFIG_HOME
mkdir -p "$XDG_CONFIG_HOME/tum"
cat > "$XDG_CONFIG_HOME/tum/top.util" <<'EOF'
command: top
slot: t
EOF
SOCK="repro2-$$"
tmux -L "$SOCK" new-session -d -s main -x 120 -y 40
tmux -L "$SOCK" resize-window -t main -x 120 -y 40
HOST=$(tmux -L "$SOCK" list-panes -t main -F '#{pane_id}' | head -1)

# tum wrapper: runs the sourced tum function against the repro socket
run() {
  TUM_SOCKET="$SOCK" TUM_TMUX=tmux XDG_CONFIG_HOME="$XDG_CONFIG_HOME" \
  TUM_TARGET_PANE="$HOST" \
  bash -c 'export PATH="/home/z/.local/bin:$PATH"; cd /home/z/my-project/tum; source bin/tum; tum "$@"' _ "$@" 2>&1
  echo "  [rc=$?]"
}

state() {
  echo "  STATE:"
  tmux -L "$SOCK" list-panes -a -F '    #{pane_id} util=#{@tum-util} host=#{@tum-host} slot=#{@tum-slot} pos=#{@tum-position} push=#{@tum-push}' 2>&1
}

echo "=== 1. tum borrow top ==="
run borrow top
state

echo "=== 2. tum borrow --run top (adhoc, same name) ==="
run borrow --run top
state

echo "=== 3. tum ls (two 'top'? wrong name?) ==="
run ls

echo "=== 4. tum flip (context-aware) ==="
run flip
state

echo "=== 5. tum flip --picker (TPICK_PICK=1) ==="
TPICK_PICK=1 run flip --picker
state

echo "=== 6. tum borrow --picker (TPICK_PICK=1) ==="
TPICK_PICK=1 run borrow --picker
state

echo "=== 7. tum flip t (flip by slot/name) ==="
run flip t
state

tmux -L "$SOCK" kill-server 2>/dev/null
rm -rf "$XDG_CONFIG_HOME"
