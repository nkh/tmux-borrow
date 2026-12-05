#!/usr/bin/env bash
# t/steps/40-toggle.sh — Step T1: tum toggle (per-host single-slot side-pane, 0.9.0).
#
# tum toggle manages ONE toggle utility per host, parked in a per-host session
# tum-toggle-<host>. Bare hides the shown one; if hidden, shows it; if none,
# creates (the named utility, or an adhoc bash side-pane). One utility per call.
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
plan "40 — tum toggle (T1, per-host session)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
S="s40$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
tid="tum-toggle-${host#%}"

# --- T1.1: toggle creates the named utility, then hide -> show --------------
pane="$(cmd_toggle simple)"                     # create the toggle utility (shown)
assert_match "$pane" '^%[0-9]+$' "T1.1: toggle simple creates a pane"
assert_eq "$host" "$(tum_state_get "$pane" host)" "T1.1: created pane is shown (bound to host)"
assert_eq "$tid"  "$(tum_state_get "$pane" session)" "T1.1: pane stamped with the toggle session"
out="$(cmd_toggle)"                             # shown -> hide
assert_eq "$pane" "$out" "T1.1: toggle hides the shown pane (returns it)"
assert_eq ""     "$(tum_state_get "$pane" host)" "T1.1: pane hidden (host cleared)"
out2="$(cmd_toggle)"                            # hidden -> show
assert_eq "$pane"  "$out2" "T1.1: toggle shows the hidden pane again"
assert_eq "$host"  "$(tum_state_get "$pane" host)" "T1.1: pane shown again (bound to host)"

# --- T1.2: with nothing managed, toggle creates an adhoc bash side-pane ------
S2="s40b$$"; _tm new-session -d -s "$S2" -x 120 -y 30
host2="$(_tm new-window -P -F '#{pane_id}' -t "$S2" -n w)"
export TUM_TARGET_PANE="$host2"
bpane="$(cmd_toggle)"
assert_match "$bpane" '^%[0-9]+$' "T1.2: toggle creates a pane"
assert_eq "bash"   "$(tum_state_get "$bpane" util)" "T1.2: created pane is bash"
assert_eq "adhoc"  "$(tum_state_get "$bpane" src)"  "T1.2: created pane src=adhoc"
assert_eq "$host2" "$(tum_state_get "$bpane" host)" "T1.2: bash bound to host"
tid2="tum-toggle-${host2#%}"
assert_eq "$tid2"  "$(tum_state_get "$bpane" session)" "T1.2: bash stamped with host2's toggle session"
sleep 0.2
assert_eq "bash" "$(_tm display-message -p -t "$bpane" '#{pane_current_command}')" "T1.2: pane runs bash"
# toggle: hide, then show
cmd_toggle >/dev/null
assert_eq ""     "$(tum_state_get "$bpane" host)" "T1.2: toggle hides the bash pane"
cmd_toggle >/dev/null
assert_eq "$host2" "$(tum_state_get "$bpane" host)" "T1.2: toggle brings bash back"
_tm kill-session -t "$S2" 2>/dev/null || true

# --- T1.3: toggle is in bash completion and the keymap -----------------------
# shellcheck disable=SC1091
source "$HERE/../scripts/tum-completion.bash"
COMP_WORDS=(tum tog); COMP_CWORD=1
_tum_complete
assert_contains "${COMPREPLY[*]}" "toggle" "T1.3: completion offers toggle for 'tum tog'"
_tm source-file "$HERE/../scripts/tum-bindings.conf" 2>/dev/null
tk="$(_tm list-keys -T tum-root Tab 2>/dev/null)"
assert_contains "$tk" "tum toggle" "T1.3: keymap binds tum-root Tab to tum toggle"

# --- T1.4: tum break on a toggle utility moves it to the default session -----
export TUM_TARGET_PANE="$host"
# focus the toggle utility so tum_target resolves it
_tm select-pane -t "$pane"
br_out="$(cmd_break)"
assert_eq "$pane" "$br_out" "T1.4: break returns the toggle pane (not a new window)"
assert_eq "$(tum_hidden_session)" "$(tum_state_get "$pane" session)" "T1.4: break moved pane to the default session"
# it is still shown (a regular borrowed utility now)
assert_eq "$host" "$(tum_state_get "$pane" host)" "T1.4: pane still shown after break"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
