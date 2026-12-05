#!/usr/bin/env bash
# scripts/probe-position.sh — verify tum borrow --position top + flip keeps the
# pane on TOP and does not squeeze the host. Uses an adhoc sleep (no .util needed).
set -uo pipefail
export PATH="/home/z/.local/bin:$PATH"
cd /home/z/my-project/tum
XDG_CONFIG_HOME=/tmp/tum-pos-$$ ; export XDG_CONFIG_HOME
mkdir -p "$XDG_CONFIG_HOME/tum"
SOCK="pos-$$"
tmux -L "$SOCK" new-session -d -s main -x 120 -y 40
tmux -L "$SOCK" resize-window -t main -x 120 -y 40
tmux -L "$SOCK" send-keys -t main "export PATH=/home/z/.local/bin:\$PATH XDG_CONFIG_HOME=$XDG_CONFIG_HOME TUM_NO_TPICK=1 TUM_SOCKET=$SOCK TUM_TMUX=tmux; unset TMUX; cd /home/z/my-project/tum; source bin/tum" C-m
sleep 0.4
tmux -L "$SOCK" split-window -h -t main   # two horizontal panes
sleep 0.3
HOST=$(tmux -L "$SOCK" list-panes -t main -F '#{pane_id}' | head -1)
echo "HOST=$HOST"
# borrow an adhoc sleep at the TOP position
tmux -L "$SOCK" send-keys -t "$HOST" "tum borrow mymon --position top -- sleep 300 >scripts/borrow-out.txt 2>&1; echo RC=\$? >>scripts/borrow-out.txt" C-m
sleep 1.2
cat scripts/borrow-out.txt
echo "=== after borrow --position top (utility ABOVE host) ==="
tmux -L "$SOCK" list-panes -t main -F '#{pane_id} L=#{pane_left} T=#{pane_top} #{pane_width}x#{pane_height} util=#{@tum-util} pos=#{@tum-position}'
UTIL=$(tmux -L "$SOCK" list-panes -t main -F '#{pane_id} #{@tum-util}' | awk '$2!=""{print $1; exit}')
echo "UTIL=$UTIL"
# flip hide
tmux -L "$SOCK" send-keys -t "$HOST" "tum flip >/dev/null 2>&1" C-m
sleep 0.6
echo "=== after flip (hide) ==="
tmux -L "$SOCK" list-panes -t main -F '#{pane_id} L=#{pane_left} T=#{pane_top} #{pane_width}x#{pane_height} util=#{@tum-util}'
# flip show
tmux -L "$SOCK" send-keys -t "$HOST" "tum flip >/dev/null 2>&1" C-m
sleep 0.8
echo "=== after flip (show) — utility must be ABOVE host (T=0), host wide ==="
tmux -L "$SOCK" list-panes -t main -F '#{pane_id} L=#{pane_left} T=#{pane_top} #{pane_width}x#{pane_height} util=#{@tum-util} pos=#{@tum-position}'
HW=$(tmux -L "$SOCK" display-message -p -t "$HOST" '#{pane_width}')
UT=$(tmux -L "$SOCK" display-message -p -t "$UTIL" '#{pane_top}')
UW=$(tmux -L "$SOCK" display-message -p -t "$UTIL" '#{pane_width}')
echo "host width=$HW  utility top=$UT  utility width=$UW"
PASS=1
[[ "$HW" -gt 5 ]] || { echo "FAIL: host squeezed to $HW cols"; PASS=0; }
[[ "$UT" -eq 0 ]] || { echo "FAIL: utility not on top (top=$UT)"; PASS=0; }
[[ "$PASS" -eq 1 ]] && echo "PASS: position stable — utility back on top, host not squeezed"
tmux -L "$SOCK" kill-server 2>/dev/null
rm -rf "$XDG_CONFIG_HOME"