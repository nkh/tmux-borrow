#!/usr/bin/env bash
# t/steps/16-geometry.sh — Step 3.4: geometry is captured only on tum commands (N5).
# No background process watches pane sizes: geom is empty until a tum command
# (hide/push) captures it, and is read at show/pop. Resizing a pane live does NOT
# update geom; the next hide captures the then-current size; show restores it.
# (The push/pop half of this property is covered by step 17.)
# Run:  make test-16-geometry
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

plan "16 — geometry captured only on tum commands (N5)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s16$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

p1="$(cmd_borrow simple)"
assert_eq "" "$(tum_state_get "$p1" geometry)" "geom empty at borrow (no capture yet)"

# resize the pane LIVE (not via a tum command)
_tm resize-pane -t "$p1" -x 40 -y 20
resized="$(_tm display-message -p -t "$p1" '#{pane_width}x#{pane_height}')"
assert_eq "" "$(tum_state_get "$p1" geometry)" "geom unchanged after a live resize (no background capture)"

# flip hide -> geom now reflects the live-resized size
cmd_flip 1 >/dev/null
assert_eq "$resized" "$(tum_state_get "$p1" geometry)" "hide: geom captures the then-current size"

# flip show -> the pane is restored to that size
cmd_flip 1 >/dev/null
live="$(_tm display-message -p -t "$p1" '#{pane_width}x#{pane_height}')"
assert_eq "$resized" "$live" "show: pane restored to the captured geom"

# resize again while shown, then hide -> geom reflects the LATEST size
_tm resize-pane -t "$p1" -x 80 -y 25
resized2="$(_tm display-message -p -t "$p1" '#{pane_width}x#{pane_height}')"
cmd_flip 1 >/dev/null
assert_eq "$resized2" "$(tum_state_get "$p1" geometry)" "hide again: geom reflects the latest resize"
# and show restores the latest
cmd_flip 1 >/dev/null
live2="$(_tm display-message -p -t "$p1" '#{pane_width}x#{pane_height}')"
assert_eq "$resized2" "$live2" "show again: restored to the latest captured geom"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"