#!/usr/bin/env bash
# t/steps/97-toggle-parity.sh — Step C5 (0.10.0): tum toggle ad-hoc parity.
# toggle's create branch now routes through cmd_borrow (like borrow/run), so it
# accepts -- <cmd> (run something other than bash), --hidden (park on create),
# and --name (name the ad-hoc pane). Bare `tum toggle` is unchanged (still a
# bash side-pane via the same _tum_adhoc_create call).
# Run:  make test-97-toggle-parity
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

plan "97 — tum toggle -- <cmd> / --hidden / --name (C5)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
S="s97$$"
_tm new-session -d -s "$S" -x 200 -y 50
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n host)"
export TUM_TARGET_PANE="$host"
tid="$(_tum_toggle_session "$host")"

# --- A. -- <cmd> runs the command (not bash); ad-hoc owned side-pane ---------
p1="$(cmd_toggle -- sleep 1000)"
assert_eq "$host" "$(tum_state_get "$p1" home)" "A: ad-hoc toggle is owned (home=host)"
assert_eq "adhoc" "$(tum_state_get "$p1" src)" "A: src=adhoc"
assert_eq "sleep" "$(tum_state_get "$p1" util)" "A: util=sleep (command basename)"
assert_eq "$tid" "$(tum_state_get "$p1" session)" "A: stamped with the toggle lot"
assert_eq "$host" "$(tum_state_get "$p1" host)" "A: created shown (host set)"
# a second press hides it (the cycle still works on an ad-hoc pane)
cmd_toggle >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$p1" host)" "A: second press hid the ad-hoc pane"

# --- B. --hidden creates the side-pane parked (hidden) ----------------------
host2="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n host2)"
export TUM_TARGET_PANE="$host2"
tid2="$(_tum_toggle_session "$host2")"
p2="$(cmd_toggle --hidden)"
assert_eq "" "$(tum_state_get "$p2" host)" "B: --hidden created the pane parked (host cleared)"
assert_eq "$tid2" "$(tum_state_get "$p2" session)" "B: still stamped with the toggle lot"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p2" '#{session_name}')" "B: pane is in the hidden session"
# a second press shows it
cmd_toggle >/dev/null 2>&1
assert_eq "$host2" "$(tum_state_get "$p2" host)" "B: second press showed the hidden pane"

# --- C. --name names the ad-hoc pane ----------------------------------------
host3="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n host3)"
export TUM_TARGET_PANE="$host3"
p3="$(cmd_toggle --name myshell -- sleep 1000)"
assert_eq "myshell" "$(tum_state_get "$p3" util)" "C: util=myshell (--name overrides basename)"
assert_eq "adhoc" "$(tum_state_get "$p3" src)" "C: src=adhoc"

# --- D. bare toggle is still a bash side-pane (unchanged behavior) -----------
host4="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n host4)"
export TUM_TARGET_PANE="$host4"
p4="$(cmd_toggle)"
assert_eq "bash" "$(tum_state_get "$p4" util)" "D: bare toggle still names the pane 'bash'"
assert_eq "adhoc" "$(tum_state_get "$p4" src)" "D: bare toggle src=adhoc"
assert_eq "$host4" "$(tum_state_get "$p4" home)" "D: bare toggle is owned (home=host)"

# --- E. parse errors / conflicts -------------------------------------------
tum toggle --name >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "E: --name with no value exits 2"
assert_contains "$(tum toggle --name 2>&1)" "needs a value" "E: --name no-value message"

tum toggle top --hidden >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "E: name + --hidden conflicts (exit 2)"
assert_contains "$(tum toggle top --hidden 2>&1)" "ad-hoc side-panes" "E: name + --hidden conflict message"

tum toggle top -- htop >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "E: name + -- cmd conflicts (exit 2)"

tum toggle --bogus >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "E: unknown option exits 2"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
