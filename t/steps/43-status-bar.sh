#!/usr/bin/env bash
# t/steps/43-status-bar.sh — Step T6: tum status --bar (aggregate counts).
#
# `tum status --bar` prints "<glyph> <live>/<orphan>/<detached>" across every
# managed pane, for the tmux status-right. It is read-only (no panes reaped).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan() { printf '\n== %s ==\n' "$1"; }
plan "43 — tum status --bar (T6)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
tum_ensure_hidden
S="s43$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# two live (owned, shown) + one detached (pushed) + one orphan (host killed)
p1="$(cmd_borrow --run simple)"; p2="$(cmd_borrow --run simple)"; p3="$(cmd_borrow --run simple)"
export TUM_TARGET_PANE="$p3"; cmd_push >/dev/null           # p3 -> detached
S2="s43o$$"; _tm new-session -d -s "$S2" -x 120 -y 30
host2="$(_tm new-window -P -F '#{pane_id}' -t "$S2" -n w)"
export TUM_TARGET_PANE="$host2"
orb="$(cmd_borrow simple)"
_tm kill-pane -t "$host2"                                   # orb -> orphan

bar="$(cmd_status --bar)"
assert_contains "$bar" "§" "T6.1: --bar emits the borrowed glyph"
assert_contains "$bar" "2/1/1" "T6.1: --bar counts live/orphan/detached = 2/1/1"
# read-only: the orphan is still alive after --bar
assert_contains "$(_tm list-panes -a -F '#{pane_id}')" "$orb" "T6.1: --bar is read-only (orphan not reaped)"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$S2" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
