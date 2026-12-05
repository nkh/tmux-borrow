#!/usr/bin/env bash
# t/steps/13-flip-slot.sh — Step 3.1: tum flip <slot> (hide/show) + geometry.
# flip <slot> toggles the slot's bound thing: shown → move to the hidden session,
# clear host, capture geom (WxH); hidden → bring back beside its host, restore
# geom. An owned utility flipped from a non-home host is left alone (denied).
# Run:  make test-13-flip-slot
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

plan "13 — tum flip <slot> (hide/show) + geometry"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s13$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"

# --- part A: pool utility hide/show + geometry ------------------------------
export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow simple)"
assert_eq "" "$(tum_state_get "$p1" geometry)" "geom empty at borrow (not yet captured)"

# flip hide
h="$(cmd_flip 1)"
assert_eq "$p1" "$h" "flip hid the bound pane"
assert_eq "" "$(tum_state_get "$p1" host)" "hidden: host cleared"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p1" '#{session_name}')" "hidden: in the hidden session"
geom="$(tum_state_get "$p1" geometry)"
assert_match "$geom" '^[0-9]+x[0-9]+$' "hidden: geom captured (WxH)"
assert_not_contains "$(_tm list-panes -t "$(_tm display-message -p -t "$hostA" '#{window_id}')" -F '#{pane_id}')" "$p1" "hidden: gone from host's window"

# flip show
s="$(cmd_flip 1)"
assert_eq "$p1" "$s" "flip brought the same pane back"
assert_eq "$hostA" "$(tum_state_get "$p1" host)" "shown: host re-bound"
assert_eq "$(_tm display-message -p -t "$hostA" '#{window_id}')" \
          "$(_tm display-message -p -t "$p1" '#{window_id}')" "shown: back in host's window"
# geom restored: the live size matches the captured geom
live="$(_tm display-message -p -t "$p1" '#{pane_width}x#{pane_height}')"
assert_eq "$geom" "$live" "shown: geom restored to the captured size"

# --- part B: owned utility — flipping from a non-home host does nothing ------
# tum borrow --owned --run from A makes an owned instance (home=A); slot 1 is taken, so it auto-assigns
p2="$(cmd_borrow --owned --run simple)"
slot2="$(tum_state_get "$p2" slot)"
assert_eq "$hostA" "$(tum_state_get "$p2" home)" "owned: home=A"
# hide it from A
cmd_flip "$slot2" >/dev/null
assert_eq "" "$(tum_state_get "$p2" host)" "owned: hidden from home"
# from B, flipping that slot is denied (owned, home=A != B)
export TUM_TARGET_PANE="$hostB"
rc=0; cmd_flip "$slot2" >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "owned: flip from non-home denied"; else fail "owned: flip from non-home should be denied"; fi
assert_eq "" "$(tum_state_get "$p2" host)" "owned: still hidden (untouched by B)"
# but from A (home), flip shows it again
export TUM_TARGET_PANE="$hostA"
cmd_flip "$slot2" >/dev/null
assert_eq "$hostA" "$(tum_state_get "$p2" host)" "owned: flip from home shows it"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"