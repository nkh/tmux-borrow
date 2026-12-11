#!/usr/bin/env bash
# t/steps/57-toggle-session.sh — Step 11 (0.9.0): toggle per-host session model.
# Verifies each host gets its own tum-toggle-<host> session, the single-slot
# invariant (one toggle utility per host), and that the toggle session is
# @tum-managed (so the Step 19 cleanup pass can find it).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "57 — toggle per-host session + single-slot"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/logs.util"
S="s57$$"
_tm new-session -d -s "$S" -x 140 -y 40
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"

# --- A. _tum_toggle_session strips the % and names the per-host lot ---
assert_eq "tum-toggle-${hostA#%}" "$(_tum_toggle_session "$hostA")" "A: hostA toggle session name"
assert_eq "tum-toggle-${hostB#%}" "$(_tum_toggle_session "$hostB")" "A: hostB toggle session name"

# --- B. hostA and hostB get distinct toggle utilities in distinct sessions ---
export TUM_TARGET_PANE="$hostA"
pa="$(cmd_toggle top)"
export TUM_TARGET_PANE="$hostB"
pb="$(cmd_toggle logs)"
assert_eq "tum-toggle-${hostA#%}" "$(tum_state_get "$pa" session)" "B: hostA pane in hostA's lot"
assert_eq "tum-toggle-${hostB#%}" "$(tum_state_get "$pb" session)" "B: hostB pane in hostB's lot"
# distinct panes
[[ "$pa" != "$pb" ]] && ok "B: two hosts -> two distinct toggle panes" || fail "B: hosts shared a pane"

# --- C. the toggle session is @tum-managed (cleanup pass can find it) ---
lotA="tum-toggle-${hostA#%}"
assert_eq "1" "$(_tm show-options -v -t "$lotA" @tum-managed 2>/dev/null)" "C: hostA toggle lot is @tum-managed"

# --- D. single-slot: toggling a second name on hostA reuses the slot (hides
#     the first only after a hide; bare toggle on hostA toggles its one slot) ---
export TUM_TARGET_PANE="$hostA"
out="$(cmd_toggle)"                      # hostA's slot is shown (top) -> hide it
assert_eq "$pa" "$out" "D: bare toggle hides hostA's one slot"
assert_eq ""  "$(tum_state_get "$pa" host)" "D: hostA slot hidden"
out2="$(cmd_toggle)"                     # hidden -> show
assert_eq "$pa"  "$out2" "D: bare toggle shows hostA's slot again"
assert_eq "$hostA" "$(tum_state_get "$pa" host)" "D: hostA slot shown again"

# --- E. hiding hostA's slot parks it in hostA's toggle session (not default) ---
cmd_toggle >/dev/null                    # hide hostA's slot
assert_eq "$lotA" "$(_tm display-message -p -t "$pa" '#{session_name}')" "E: hidden toggle pane parks in hostA's lot"

# --- F. tum break moves hostB's toggle utility to the default session ---
export TUM_TARGET_PANE="$hostB"
_tm select-pane -t "$pb"
cmd_break >/dev/null
assert_eq "$(tum_hidden_session)" "$(tum_state_get "$pb" session)" "F: break moved hostB pane to default session"
assert_eq "$hostB" "$(tum_state_get "$pb" host)" "F: pane still shown after break"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
