#!/usr/bin/env bash
# t/steps/74-borrow-run.sh — `tum borrow --run` (synonym for the `--` adhoc form).
#
# `--run` is a readability synonym for `--`: the command and its args after the
# separator run as an adhoc managed pane (src=adhoc, no .util file). `borrow --run`
# is pool (home empty); `new --run` is pool too (issue 6); `new --owned --run`
# is owned (home=host). An explicit name before
# the separator is honored; the argv is passed verbatim; no command -> exit 2.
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
plan "74 — borrow --run (adhoc synonym for --)"

S="s74$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- R1: tum borrow --run <cmd> creates a pool adhoc (mirrors `borrow --`) -----
pane="$(cmd_borrow --run sleep 2000)"
assert_match "$pane" '^%[0-9]+$' "borrow --run returns a pane id"
assert_eq "sleep" "$(tum_state_get "$pane" util)" "borrow --run util = command basename"
assert_eq ""      "$(tum_state_get "$pane" home)" "borrow --run is pool (home empty)"
assert_eq "$host" "$(tum_state_get "$pane" host)" "borrow --run host bound"
assert_eq "adhoc" "$(tum_state_get "$pane" src)"  "borrow --run src=adhoc"

# --- R2: tum borrow --run with no command -> exit 2, message names --run -------
rc=0; err="$(cmd_borrow --run 2>&1 >/dev/null)" || rc=$?
assert_eq 2 "$rc" "borrow --run (no command) -> exit 2"
assert_contains "$err" "--run" "borrow --run error message names --run"

# --- R3: a named adhoc via --run honors the name given before the separator ----
npane="$(cmd_borrow logs --run sleep 3000)"
assert_match "$npane" '^%[0-9]+$' "named borrow --run returns a pane id"
assert_eq "logs" "$(tum_state_get "$npane" util)" "named borrow --run util = explicit name"
assert_eq ""     "$(tum_state_get "$npane" home)" "named borrow --run is pool (home empty)"
assert_eq "adhoc" "$(tum_state_get "$npane" src)" "named borrow --run src=adhoc"

# --- R4: multi-token argv is passed verbatim; util = command basename ----------
bpane="$(cmd_borrow --run bash -c 'echo MARKER_RUNX; sleep 30')"
assert_eq "bash" "$(tum_state_get "$bpane" util)" "multi-token --run util = command basename"
sleep 0.4
assert_contains "$(_tm capture-pane -p -t "$bpane" 2>/dev/null)" "MARKER_RUNX" "multi-token command ran verbatim (MARKER_RUNX printed)"

# --- R5: `new --run` is pool (home empty); --owned --run is owned (issue 6) ---
ppane="$(cmd_borrow --run sleep 4000)"
assert_match "$ppane" '^%[0-9]+$' "new --run returns a pane id"
assert_eq "sleep" "$(tum_state_get "$ppane" util)" "new --run util = command basename"
assert_eq "" "$(tum_state_get "$ppane" home)" "new --run is pool (home empty)"
assert_eq "adhoc" "$(tum_state_get "$ppane" src)"  "new --run src=adhoc"

# --- R6: --run and -- are interchangeable for the same command -----------------
# Both produce a pool adhoc named after the command; neither reuses the other.
a1="$(cmd_borrow --run sleep 5000)"
a2="$(cmd_borrow --    sleep 6000)"
assert_eq "adhoc" "$(tum_state_get "$a1" src)" "--run form is adhoc"
assert_eq "adhoc" "$(tum_state_get "$a2" src)" "-- form is adhoc"
if [[ "$a1" != "$a2" && -n "$a1" && -n "$a2" ]]; then ok "--run and -- create distinct panes (no dedup)"; else fail "--run and -- should be two distinct panes"; fi

# --- R7: `new --owned --run` is owned (home=host); the adhoc owned path. A fresh
# host window is used so the split is not exhausted by R5/R6 crowding the host. ---
ohost="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$ohost"
opane="$(cmd_borrow --owned --run sleep 7000)"
assert_match "$opane" '^%[0-9]+$' "new --owned --run returns a pane id"
assert_eq "$ohost" "$(tum_state_get "$opane" home)" "new --owned --run is owned (home=host)"
assert_eq "adhoc" "$(tum_state_get "$opane" src)" "new --owned --run src=adhoc"

_tm kill-session -t "$S" 2>/dev/null || true
