#!/usr/bin/env bash
# t/steps/39-window-adopt.sh — Step E: adopt a whole window as a flip-flop group.
#
# `tum adopt --window` adopts the current window's OTHER panes (not the focused
# host) as a managed layout group sharing one group slot, so `tum flip <slot>`
# hides/shows them as a unit. The focused pane stays unmanaged (the anchor).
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
plan "39 — whole-window adopt (E)"

S="s39$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
a="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
b="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"

# --- E1: adopt --window adopts the other panes as a group --------------------
gslot="$(cmd_adopt --window 2>/dev/null)"
assert_match "$gslot" '^[0-9a-z]$' "E1: adopt --window returns a group slot"
if tum_state_has_prefix "$a"; then ok "E1: pane a adopted"; else fail "E1: pane a should be managed"; fi
if tum_state_has_prefix "$b"; then ok "E1: pane b adopted"; else fail "E1: pane b should be managed"; fi
if ! tum_state_has_prefix "$host"; then ok "E1: host stays unmanaged (anchor)"; else fail "E1: host should stay unmanaged"; fi
assert_eq "$host" "$(tum_state_get "$a" host)" "E1: a bound to host"
assert_eq "adopted-window" "$(tum_state_get "$a" src)" "E1: a src=adopted-window"
assert_contains "$(tum_state_get "$a" layout)" ":$gslot" "E1: a lay ends with the group slot"
assert_contains "$(tum_state_get "$b" layout)" ":$gslot" "E1: b lay ends with the group slot"

# --- E2: tum flip <gslot> hides/shows the whole group as a unit ---------------
cmd_flip "$gslot" >/dev/null                  # hide all members
assert_eq "" "$(tum_state_get "$a" host)" "E2: a hidden (host cleared)"
assert_eq "" "$(tum_state_get "$b" host)" "E2: b hidden (host cleared)"
win="$(_tm display-message -p -t "$host" '#{window_id}')"
winpanes="$(_tm list-panes -t "$win" -F '#{pane_id}')"
assert_contains "$winpanes" "$host" "E2: host anchor still in the window"
assert_not_contains "$winpanes" "$a" "E2: a moved to the hidden session"
assert_not_contains "$winpanes" "$b" "E2: b moved to the hidden session"
cmd_flip "$gslot" >/dev/null                  # show all members again
assert_eq "$host" "$(tum_state_get "$a" host)" "E2: a shown again (bound to host)"
assert_eq "$host" "$(tum_state_get "$b" host)" "E2: b shown again (bound to host)"
winpanes2="$(_tm list-panes -t "$win" -F '#{pane_id}')"
assert_contains "$winpanes2" "$a" "E2: a back in the window"
assert_contains "$winpanes2" "$b" "E2: b back in the window"

# --- E3: the adopted group is visible in tum ls ------------------------------
ls_out="$(cmd_ls)"
assert_contains "$ls_out" "adopt-$a" "E3: ls lists adopted member a"
assert_contains "$ls_out" "adopt-$b" "E3: ls lists adopted member b"

_tm kill-session -t "$S" 2>/dev/null || true
