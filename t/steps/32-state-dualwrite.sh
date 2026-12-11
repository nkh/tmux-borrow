#!/usr/bin/env bash
# t/steps/32-state-dualwrite.sh — Step A2: @tum-state is the sole state store.
#
# tum_state_init / tum_state_set persist the state string to the pane-scope
# @tum-state option ONLY — the pane title is never written (state is not stored
# in the title). tum_state_wipe unsets @tum-state. tum_state_set rebuilds from
# @tum-state, so a set does not lose fields. A managed pane's title stays free
# for the program (or the user) to use.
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
plan "32 — @tum-state sole store (no title mirror)"

S="s32$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
pane="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"

# init writes the @tum-* options and does NOT touch the pane title
tum_state_init "$pane" "simple" "$host" "" "1" "" "defined" "" ""
assert_eq "simple" "$(tum_state_get "$pane" util)" "@tum-util carries simple"
assert_eq "$host"  "$(tum_state_get "$pane" host)" "@tum-host carries host=<host>"
title="$(_tm display-message -p -t "$pane" '#{pane_title}' 2>/dev/null)"
assert_not_contains "$title" "util=simple" "title does NOT carry state (store is the @tum-* options, not the title)"

# set updates the @tum-* option; the title is still untouched
tum_state_set "$pane" host ""
assert_eq ""        "$(tum_state_get "$pane" host)"  "set cleared host in @tum-host"
assert_eq "simple"  "$(tum_state_get "$pane" util)"  "set preserved util in @tum-util"
title2="$(_tm display-message -p -t "$pane" '#{pane_title}' 2>/dev/null)"
assert_not_contains "$title2" "util=simple" "title still free of state after set"

# set writes the individual @tum-* option (applies a new field, keeps the rest)
tum_state_set "$pane" slot "9"
assert_eq "9"       "$(tum_state_get "$pane" slot)"  "set applied the new field"
assert_eq "simple"  "$(tum_state_get "$pane" util)"  "set preserved util (read from @tum-util)"

# wipe unsets every @tum-* option
tum_state_wipe "$pane"
assert_eq "" "$(tum_state_get "$pane" util)" "wipe unset @tum-util"

# an unmanaged pane has no @tum-util
assert_eq "" "$(tum_state_get "$host" util)" "unmanaged pane has empty @tum-util"

# scanners read the @tum-* options (the sole store)
tum_state_init "$pane" "logs" "$host" "" "2" "" "defined" "" ""
assert_contains "$(cmd_ls)" "logs" "ls reads @tum-* options"

_tm kill-session -t "$S" 2>/dev/null || true
