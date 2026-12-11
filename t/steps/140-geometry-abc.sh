#!/usr/bin/env bash
# t/steps/140-geometry-abc.sh — geometry rework U3 (bug 3): A/B/C — B flipped
# away, A resized into B's space, B flipped back. B must NOT force the old tree;
# A keeps its new size; no pane in the window drops below the floor (20x6).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "140 — geometry rework: A/B/C no-squash (U3)"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/a.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/b.util"
printf 'command: sleep\nargs: 1000\nslot: 3\n' > "$XDG/tum/c.util"
S="s140$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostH="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$hostH"
A="$(cmd_borrow a)"; B="$(cmd_borrow b)"; C="$(cmd_borrow c)"
cmd_flip 2 >/dev/null            # hide B
_tm resize-pane -t "$A" -x 130   # A grows into B's old space
cmd_flip 2 >/dev/null            # B back
win="$(_tm display-message -p -t "$hostH" '#{window_id}')"
Aw="$(_tm display-message -p -t "$A" '#{pane_width}')"
ok1=1; ok2=1
for p in $(_tm list-panes -t "$win" -F '#{pane_id}'); do
  w="$(_tm display-message -p -t "$p" '#{pane_width}')"; h="$(_tm display-message -p -t "$p" '#{pane_height}')"
  [ "$w" -lt 20 ] && ok1=0; [ "$h" -lt 6 ] && ok2=0
done
if (( ok1 )); then ok "no pane below the width floor (A kept ${Aw}x)"; else fail "a pane fell below the 20-col floor"; fi
if (( ok2 )); then ok "no pane below the height floor"; else fail "a pane fell below the 6-row floor"; fi
(( Aw >= 100 )) && ok "A keeps its resized width (~130, got $Aw)" || fail "A was squashed (got $Aw)"
assert_eq "$hostH" "$(tum_state_get "$B" host)" "B is shown again, bound to its host"
_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
