#!/usr/bin/env bash
# scripts/repro3.sh — verify the no-fzf display-popup path with an ATTACHED
# client. Attaches a client via a PTY (script -e), then runs tum commands that
# trigger the picker; the fake tpick exits 2 on --popup (no fzf), so tum's
# exit-2 retry must float its OWN display-popup and read the selection back.
set -uo pipefail
export PATH="/home/z/.local/bin:$PATH"
cd /home/z/my-project/tum
XDG_CONFIG_HOME=/tmp/tum-repro3-$$ ; export XDG_CONFIG_HOME
mkdir -p "$XDG_CONFIG_HOME/tum"
cat > "$XDG_CONFIG_HOME/tum/top.util" <<'EOF'
command: top
slot: t
EOF
SOCK="repro3-$$"
tmux -L "$SOCK" new-session -d -s main -x 120 -y 40
tmux -L "$SOCK" resize-window -t main -x 120 -y 40
HOST=$(tmux -L "$SOCK" list-panes -t main -F '#{pane_id}' | head -1)

# Attach a client via a PTY so display-popup has a target.
script -qec "tmux -L $SOCK attach" /dev/null >/dev/null 2>&1 &
ATTACH_PID=$!
sleep 0.5
echo "attached clients: $(tmux -L "$SOCK" list-clients -F '#{client_name}' 2>/dev/null | wc -l)"

run() {
  TUM_SOCKET="$SOCK" TUM_TMUX=tmux XDG_CONFIG_HOME="$XDG_CONFIG_HOME" \
  TUM_TARGET_PANE="$HOST" TPICK_PICK="${TPICK_PICK:-1}" \
  bash -c 'export PATH="/home/z/.local/bin:$PATH"; cd /home/z/my-project/tum; source bin/tum; tum "$@"' _ "$@" 2>&1
  echo "  [rc=$?]"
}

echo "=== A. tum borrow top (no picker) ==="
run borrow top

echo "=== B. tum borrow --picker (fake tpick exit-2 → display-popup wrap) ==="
TPICK_PICK=1 run borrow --picker
echo "  STATE:"
tmux -L "$SOCK" list-panes -a -F '    #{pane_id} util=#{@tum-util} host=#{@tum-host} slot=#{@tum-slot}'

echo "=== C. tum flip (two shown → picker → display-popup wrap) ==="
run borrow --run top >/dev/null 2>&1   # second 'top' so flip has 2 shown
TPICK_PICK=1 run flip
echo "  STATE:"
tmux -L "$SOCK" list-panes -a -F '    #{pane_id} util=#{@tum-util} host=#{@tum-host} slot=#{@tum-slot}'

echo "=== D. tum flip --picker ==="
TPICK_PICK=1 run flip --picker
echo "  STATE:"
tmux -L "$SOCK" list-panes -a -F '    #{pane_id} util=#{@tum-util} host=#{@tum-host} slot=#{@tum-slot}'

kill "$ATTACH_PID" 2>/dev/null
tmux -L "$SOCK" kill-server 2>/dev/null
rm -rf "$XDG_CONFIG_HOME"