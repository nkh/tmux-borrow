#!/usr/bin/env bash
# t/steps/92-status-glyph.sh — issue A1: host glyph only on the parking host.
# A pool utility parked from hostA must make hostA show the host glyph, but a
# DIFFERENT pane (hostB, which never borrowed it) must NOT — previously every
# pane showed the glyph whenever any pool utility was parked, because pool
# utilities are "reusable by any host". The glyph now keys off @tum-parkhost
# (set on park, cleared on unpark), so only the pane that actually parked the
# utility gets the reminder.
# Run:  make test-92-status-glyph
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

plan "92 — status glyph only on the parking host (A1)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s92$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"
export TUM_TARGET_PANE="$hostA"

# hostA borrows a POOL utility (no --owned) and parks it -> hostA gets the glyph
p1="$(cmd_borrow simple)"
cmd_flip >/dev/null        # park p1 (hostA recorded as parkhost)
outA="$(cmd_status "$hostA")"
assert_contains "$outA" "÷" "hostA (parked the pool utility) emits the host glyph"

# hostB is a different pane that never touched the utility -> NO glyph.
# This is the A1 bug: previously hostB also showed ÷ because pool utilities are
# reusable by any host.
outB="$(cmd_status "$hostB")"
assert_eq "" "$outB" "hostB (never borrowed it) emits nothing — no spurious glyph"

# flip it back to hostA -> hostA emits nothing again (visible); hostB still nothing
cmd_flip >/dev/null
assert_eq "" "$(cmd_status "$hostA")" "hostA with the utility shown again emits nothing"
assert_eq "" "$(cmd_status "$hostB")" "hostB still emits nothing after the flip-back"

# owned utility parked from hostA -> only hostA (its home) shows the glyph.
# Uses a distinct name so `tum flip <name>` is unambiguous (p1 is also 'simple').
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/owned.util"
p2="$(cmd_borrow --owned owned 2>/dev/null)"
[[ -n "$p2" ]] || { echo "92: could not create an owned utility" >&2; exit 1; }
cmd_flip owned >/dev/null        # park the owned utility (hostA recorded as parkhost)
assert_contains "$(cmd_status "$hostA")" "÷" "hostA (home of the parked owned utility) emits the host glyph"
assert_eq "" "$(cmd_status "$hostB")" "hostB still emits nothing for hostA's owned utility"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
