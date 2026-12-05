#!/usr/bin/env bash
# t/steps/27-status.sh — Step 6.3: tum status (glyphs).
# A host pane emits the host glyph (default ÷, configurable via @tum-host-glyph)
# when a utility is PARKED (hidden) for it — a reminder something can be flipped
# back; a shown utility is visible already, so it emits nothing. A borrowed pane
# emits the borrowed glyph (default §, via @tum-borrowed-glyph) plus the utility
# name; an orphan (host gone) gets a leading !.
# Run:  make test-27-status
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

plan "27 — tum status (glyphs)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s27$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

# a host with nothing attached emits nothing
out="$(cmd_status)"; assert_eq "" "$out" "host with nothing emits nothing"

# borrow (shown) -> host emits NOTHING (the utility is visible beside it)
p1="$(cmd_borrow simple)"
out="$(cmd_status)"; assert_eq "" "$out" "host with a SHOWN utility emits nothing (visible)"

# the borrowed pane itself emits the borrowed glyph + utility name
out="$(cmd_status "$p1")"
assert_contains "$out" "§" "borrowed pane emits the borrowed glyph"
assert_contains "$out" "simple" "borrowed pane emits the utility name"

# hide it -> host now emits the host glyph (parked-utility reminder)
cmd_flip >/dev/null
out="$(cmd_status)"; assert_contains "$out" "÷" "host with a HIDDEN (parked) utility emits the host glyph"

# show it again -> host emits nothing (visible once more)
cmd_flip >/dev/null
out="$(cmd_status)"; assert_eq "" "$out" "host with the utility shown again emits nothing"

# orphan: kill the host -> the borrowed pane's host is gone -> leading !
_tm_kill "$hostA"
out="$(cmd_status "$p1")"
assert_contains "$out" "!" "orphan borrowed pane gets a leading !"
assert_contains "$out" "simple" "orphan still names the utility"
_tm_kill "$p1" 2>/dev/null || true

# configurable glyphs via @tum-* options
_tm set-option -g @tum-host-glyph "H"
_tm set-option -g @tum-borrowed-glyph "B"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"
export TUM_TARGET_PANE="$hostB"
p2="$(cmd_borrow simple)"
out="$(cmd_status)"; assert_eq "" "$out" "custom glyph: shown utility -> host emits nothing"
cmd_flip >/dev/null      # hide p2 -> host emits the custom glyph
assert_contains "$(cmd_status)" "H" "custom host glyph via @tum-host-glyph (hidden utility)"
assert_contains "$(cmd_status "$p2")" "B" "custom borrowed glyph via @tum-borrowed-glyph"
assert_contains "$(cmd_status "$p2")" "simple" "custom borrowed glyph still pairs with the name"
_tm set-option -gu @tum-host-glyph 2>/dev/null || true
_tm set-option -gu @tum-borrowed-glyph 2>/dev/null || true

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"