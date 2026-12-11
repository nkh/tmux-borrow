#!/usr/bin/env bash
# t/steps/142-clamp-restore.sh — U2/U7: a restore whose recorded size no longer
# fits is clamped (restored at the available size, others never below floor).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "142 — restore clamps to the window (U2/U7)"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/big.util"
S="s142$$"
_tm new-session -d -s "$S" -x 120 -y 50
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
p="$(cmd_borrow big)"
_tm resize-pane -t "$p" -x 100     # nearly the whole window
cmd_flip 1 >/dev/null               # hide (100 wide recorded)
_tm resize-window -t "$(_tm display-message -p -t "$host" '#{window_id}')" -x 70   # window SHRINKS
cmd_flip 1 >/dev/null               # show: 100 no longer fits
w="$(_tm display-message -p -t "$p" '#{pane_width}')"
hw="$(_tm display-message -p -t "$host" '#{pane_width}')"
(( w <= 70 )) && ok "clamped to the window (pane $w <= 70)" || fail "restore exceeded the window (pane $w)"
(( hw >= 20 )) && ok "host never below the floor (host $hw)" || fail "host crushed to $hw"
_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
