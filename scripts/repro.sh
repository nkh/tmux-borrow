#!/usr/bin/env bash
# scripts/repro.sh — reproduce the user's exact scenario with a fake tpick,
# tracing @tum-* state after every command so the bug is visible, not hidden.
set -uo pipefail
export PATH="/home/z/.local/bin:$PATH"
cd /home/z/my-project/tum
XDG_CONFIG_HOME=/tmp/tum-repro-$$ ; export XDG_CONFIG_HOME
mkdir -p "$XDG_CONFIG_HOME/tum"
cat > "$XDG_CONFIG_HOME/tum/top.util" <<'EOF'
command: top
slot: t
EOF
SOCK="repro-$$"
tmux -L "$SOCK" new-session -d -s main -x 120 -y 40
tmux -L "$SOCK" resize-window -t main -x 120 -y 40
# Run tum as the INSTALLED script would run (external, not sourced), via a helper
# that sets the socket env. This mirrors real keymap/CLI use.
cat > /tmp/tum-repro-runner-$$ <<EOF
#!/usr/bin/env bash
export PATH="/home/z/.local/bin:\$PATH"
export XDG_CONFIG_HOME="$XDG_CONFIG_HOME"
export TUM_SOCKET="$SOCK"
export TUM_TMUX=tmux
unset TMUX
cd /home/z/my-project/tum
source bin/tum
tum "\$@"
EOF
chmod +x /tmp/tum-repro-runner-$$
RUN=/tmp/tum-repro-runner-$$
tmux -L "$SOCK" send-keys -t main "export PATH=/home/z/.local/bin:\$PATH; cd /home/z/my-project/tum" C-m
sleep 0.3

state() {
  echo "--- panes (id  util  host  home  slot  pos  push  session) ---"
  tmux -L "$SOCK" list-panes -a -F '#{pane_id}  util=#{@tum-util}  host=#{@tum-host}  home=#{@tum-home}  slot=#{@tum-slot}  pos=#{@tum-position}  push=#{@tum-push}  sess=#{@tum-session}' 2>&1
}

echo "========================================"
echo "1. tum borrow top  (defined utility)"
echo "========================================"
tmux -L "$SOCK" send-keys -t main "$RUN borrow top 2>&1 | head -3; echo RC=\$?" C-m
sleep 1
state

echo ""
echo "========================================"
echo "2. tum borrow --run top  (adhoc, same name 'top')"
echo "========================================"
tmux -L "$SOCK" send-keys -t main "$RUN borrow --run top 2>&1 | head -3; echo RC=\$?" C-m
sleep 1
state

echo ""
echo "========================================"
echo "3. tum ls  (does it show TWO 'top'? or a wrong name?)"
echo "========================================"
tmux -L "$SOCK" send-keys -t main "$RUN ls 2>&1; echo RC=\$?" C-m
sleep 1

echo ""
echo "========================================"
echo "4. tum flip  (context-aware — does it work?)"
echo "========================================"
tmux -L "$SOCK" send-keys -t main "$RUN flip 2>&1; echo RC=\$?" C-m
sleep 1
state

echo ""
echo "========================================"
echo "5. tum flip --picker  (does nothing?)"
echo "========================================"
tmux -L "$SOCK" send-keys -t main "TPICK_PICK=1 $RUN flip --picker 2>&1; echo RC=\$?" C-m
sleep 1
state

echo ""
echo "========================================"
echo "6. tum borrow --picker  (does nothing?)"
echo "========================================"
tmux -L "$SOCK" send-keys -t main "TPICK_PICK=1 $RUN borrow --picker 2>&1; echo RC=\$?" C-m
sleep 1
state

tmux -L "$SOCK" kill-server 2>/dev/null
rm -rf "$XDG_CONFIG_HOME" /tmp/tum-repro-runner-$$
