#!/usr/bin/env bash
# t/steps/70-sticky-position.sh — Step 24 (0.9.0): @tum-* consistency + sticky position.
# A pane repositioned with `tum position` stores its side in @tum-position and
# restores that side when later flipped back (tum_unpark honors the stored side).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "70 — sticky position (@tum-position) + @tum-* consistency"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
S="s70$$"
_tm new-session -d -s "$S" -x 160 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
p="$(cmd_borrow top)"

# --- A. _tum_side_flags maps each side to the right join-pane flags ---
assert_eq "-h"    "$(_tum_side_flags right)"  "A: right -> -h"
assert_eq "-h -b" "$(_tum_side_flags left)"   "A: left -> -h -b"
assert_eq "-v"    "$(_tum_side_flags bottom)" "A: bottom -> -v"
assert_eq "-v -b" "$(_tum_side_flags top)"    "A: top -> -v -b"

# --- B. tum position stores @tum-position on the pane ---
tum position bottom top >/dev/null 2>&1
assert_eq "bottom" "$(tum_state_get "$p" position)" "B: @tum-position stored after position bottom"

# --- C. sticky: after hide+show, the pane comes back on the stored side (bottom) ---
tum flip top >/dev/null 2>&1           # hide
assert_eq "" "$(tum_state_get "$p" host)" "C: pane hidden"
tum flip top >/dev/null 2>&1           # show -> tum_unpark reads @tum-position=bottom
assert_eq "$host" "$(tum_state_get "$p" host)" "C: pane shown again"
# bottom means the pane's pane_top > host's pane_top
pt="$(_tm display-message -p -t "$p" '#{pane_top}')"
ht="$(_tm display-message -p -t "$host" '#{pane_top}')"
[[ "$pt" -gt "$ht" ]] && ok "C: pane restored to bottom (pt=$pt ht=$ht)" || fail "C: pane not on bottom (pt=$pt ht=$ht)"

# --- D. changing the side updates @tum-position ---
tum position right top >/dev/null 2>&1
assert_eq "right" "$(tum_state_get "$p" position)" "D: @tum-position updated to right"
tum flip top >/dev/null 2>&1; tum flip top >/dev/null 2>&1
# right means pane_left > host's pane_left
pl="$(_tm display-message -p -t "$p" '#{pane_left}')"
hl="$(_tm display-message -p -t "$host" '#{pane_left}')"
[[ "$pl" -gt "$hl" ]] && ok "D: pane restored to right (pl=$pl hl=$hl)" || fail "D: pane not on right (pl=$pl hl=$hl)"

# --- E. no stored position -> default right (back-compat) ---
tum_state_set "$p" position "" 2>/dev/null
tum flip top >/dev/null 2>&1; tum flip top >/dev/null 2>&1
assert_eq "$host" "$(tum_state_get "$p" host)" "E: pane shown with no stored position"

# --- F. tum_state_wipe clears @tum-position too ---
tum_state_set "$p" position left
tum_state_wipe "$p"
assert_eq "" "$(_tm show-options -p -v -t "$p" @tum-position 2>/dev/null)" "F: wipe cleared @tum-position"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
