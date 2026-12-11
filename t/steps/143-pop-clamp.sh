#!/usr/bin/env bash
# t/steps/143-pop-clamp.sh — U8: pop restores the recorded size when it fits,
# never squashes others when it doesn't.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "143 — pop restores/clamps (U8)"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/one.util"
S="s143$$"
_tm new-session -d -s "$S" -x 200 -y 50
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
p="$(cmd_borrow one)"
_tm resize-pane -t "$p" -x 40
cmd_push >/dev/null
cmd_pop >/dev/null
w0="$(_tm display-message -p -t "$p" '#{pane_width}')"
assert_eq "40" "$w0" "pop restores the recorded width when the window is unchanged"
# now shrink the window and pop again after a re-push
cmd_push >/dev/null
_tm resize-window -t "$(_tm display-message -p -t "$host" '#{window_id}')" -x 100
cmd_pop >/dev/null
hw="$(_tm display-message -p -t "$host" '#{pane_width}')"
pw="$(_tm display-message -p "$p" 2>/dev/null -t "$p" '#{pane_width}')"
(( hw >= 20 )) && ok "host never below floor after pop (host $hw)" || fail "host crushed ($hw)"
_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
