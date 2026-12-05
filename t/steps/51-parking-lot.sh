#!/usr/bin/env bash
# t/steps/51-stash.sh — Step 5 (0.9.0): stash model.
# Verifies the park/unpark primitives, the @tum-managed session tag, @tum-session
# stamped on park, and that an empty stash is killed after unpark.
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
plan "51 — stash model (tum_park/tum_unpark, @tum-managed, kill empty)"

S="s51$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
pane="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
tum_state_init "$pane" "simple" "$host" "" "1" "" "defined" "" ""

# --- A. tum_ensure_session creates a session tagged @tum-managed ---
lot="tum-pl-test$$"
tum_ensure_session "$lot"
if _tm has-session -t "$lot" 2>/dev/null; then ok "A: stash session exists"; else fail "A: session not created"; fi
assert_eq "1" "$(_tm show-options -v -t "$lot" @tum-managed 2>/dev/null)" "A: @tum-managed 1 tag set"

# --- B. tum_park moves the pane into its @tum-session lot, clears host ---
# give the pane a custom lot so we can verify it parks there (not the default)
tum_state_set "$pane" session "$lot"
tum_park "$pane"
assert_eq "$lot" "$(tum_state_get "$pane" session)" "B: @tum-session stamped"
assert_eq ""    "$(tum_state_get "$pane" host)"    "B: host cleared (hidden)"
# the pane now lives in the lot session
assert_eq "$lot" "$(_tm display-message -p -t "$pane" '#{session_name}')" "B: pane moved into the lot"

# --- C. tum_unpark moves the pane back, sets host, kills the now-empty lot ---
tum_unpark "$pane" "$host"
assert_eq "$host" "$(tum_state_get "$pane" host)" "C: host set (shown)"
assert_eq "$S"    "$(_tm display-message -p -t "$pane" '#{session_name}')" "C: pane back in host session"
# the lot is now empty -> killed
if ! _tm has-session -t "$lot" 2>/dev/null; then ok "C: empty lot killed after unpark"; else fail "C: empty lot still exists"; fi

# --- D. the default lot (tum-hidden) is also @tum-managed ---
deflot="$(tum_hidden_session)"
tum_ensure_hidden
assert_eq "1" "$(_tm show-options -v -t "$deflot" @tum-managed 2>/dev/null)" "D: default lot tagged @tum-managed"

# --- E. tum_kill_if_empty only reaps @tum-managed sessions ---
# a non-managed session is left alone even when empty
_nm="s51nm$$"
_tm new-session -d -s "$_nm" -x 50 -y 10
tum_kill_if_empty "$_nm"
if _tm has-session -t "$_nm" 2>/dev/null; then ok "E: non-managed empty session left alone"; else fail "E: non-managed session was reaped"; fi
_tm kill-session -t "$_nm" 2>/dev/null || true

# --- F. a lot with a parked pane is NOT killed ---
tum_ensure_session "$lot"
tum_state_set "$pane" session "$lot"
tum_park "$pane"
tum_kill_if_empty "$lot"
if _tm has-session -t "$lot" 2>/dev/null; then ok "F: lot with a parked pane survives kill_if_empty"; else fail "F: lot with pane was killed"; fi
# cleanup: unpark then kill session
tum_unpark "$pane" "$host"

# --- G. _tum_flip_hide delegates to tum_park (stamp + clear host) ---
tum_state_set "$pane" session ""   # reset to default lot
_tum_flip_hide "$pane"
assert_eq ""        "$(tum_state_get "$pane" host)" "G: flip_hide clears host"
assert_eq "$deflot" "$(tum_state_get "$pane" session)" "G: flip_hide stamps default lot"
_tum_flip_show "$pane" "$host"
assert_eq "$host" "$(tum_state_get "$pane" host)" "G: flip_show restores host"

_tm kill-session -t "$S" 2>/dev/null || true
