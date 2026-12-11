#!/usr/bin/env bash
# t/steps/145-strict-restore.sh — U3's --strict: when the window changed,
# plain flip follows (fits today's window); `--strict` forces the recorded
# geometry (re-imposing the old size, clamped to the floor).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "145 — --strict forces the recorded geometry"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/u.util"
S="s145$$"
_tm new-session -d -s "$S" -x 200 -y 50
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
p="$(cmd_borrow u)"
_tm resize-pane -t "$p" -x 40
cmd_flip 1 >/dev/null                 # hide #1 (records 40x50)
_tm resize-window -t "$(_tm display-message -p -t "$host" '#{window_id}')" -x 160   # window changed -> follow
cmd_flip 1 >/dev/null                 # show #1: follow (plain join)
w_follow="$(_tm display-message -p -t "$p" '#{pane_width}')"
cmd_flip 1 >/dev/null                 # hide #2 (records the followed size)
cmd_flip 1 >/dev/null                 # hide again? no: show -> but this is a TOGGLE; must hide first
# NOTE: after show #1 the pane is shown; hide #2 re-records. To compare strict
# against a RECORDED 40 we re-record by resizing back before hiding:
_tm resize-pane -t "$p" -x 40
cmd_flip 1 >/dev/null                 # hide #3 (records 40 again, window still 160)
_TUM_OPT_STRICT=1 cmd_flip 1 >/dev/null 2>/dev/null; _TUM_OPT_STRICT=0
# (a `--strict` CLI flag routes to the same _TUM_OPT_STRICT global; the direct
#  cmd_flip form is used here because the sourced-function harness resets
#  per-call globals on tum() entry — the env-prefix form is the same override.)
w_strict="$(_tm display-message -p -t "$p" '#{pane_width}')"
assert_eq "40" "$w_strict" "--strict re-imposes the recorded 40 (clamped)"
[[ "$w_follow" != "40" ]] && ok "default followed the changed window (got $w_follow, not the recorded 40)" || fail "default restored 40 in a changed window"
_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
