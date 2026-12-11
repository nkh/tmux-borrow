#!/usr/bin/env bash
# t/steps/64-session-errors.sh — Step 18 (0.9.0) + FEAT-3/#3: --session rules.
# The pane commands (adopt/borrow/complete/flip/pop/position/restore/swap/toggle)
# plus close ACCEPT --session; every other command errors with the standard
# message 'tum <cmd>: --session is not supported'. The literal 'toggle' is
# rejected everywhere (ambiguous with the tum-toggle-* lots).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "64 — --session error consistency"

# helper: run `tum <cmd> --session foo` via the dispatcher and check the error
check_reject() {
  local cmd="$1"
  tum "$cmd" --session foo >/dev/null 2>&1; local rc=$?
  assert_eq 2 "$rc" "$cmd: --session exits 2"
  local out; out="$(tum "$cmd" --session foo 2>&1)"
  assert_contains "$out" "tum $cmd: --session is not supported" "$cmd: standard message"
}

# commands that do NOT support --session (FEAT-3/#3: the pane commands now do).
for c in tag push ls check status; do
  check_reject "$c"
done

# --- the pane commands (plus adopt/close/restore) ACCEPT --session (#3) ---
# (--help short-circuits the command body; we only check the option is accepted
#  and not rejected as 'not supported'.)
for c in adopt borrow complete flip pop position restore swap toggle close; do
  out="$(tum "$c" --session 64acc --help 2>&1)"
  assert_not_contains "$out" "not supported" "$c: --session accepted (no not-supported error)"
done
_tm kill-session -t 64acc 2>/dev/null || true

# --- close accepts --session as a filter (no not-supported error) ---
out_close="$(tum close --session somelot 2>&1)"
assert_not_contains "$out_close" "not supported" "close: --session is accepted (no not-supported error)"

# --- the literal 'toggle' is rejected everywhere, including close ---
tum close --session toggle >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "close --session toggle: exits 2"
out_t="$(tum close --session toggle 2>&1)"
assert_contains "$out_t" "toggle is not allowed" "close --session toggle: rejected as ambiguous"
tum flip --session toggle >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "flip --session toggle: exits 2"
out_ft="$(tum flip --session toggle 2>&1)"
assert_contains "$out_ft" "toggle is not allowed" "flip --session toggle: rejected as ambiguous (flip accepts --session, but 'toggle' the literal is not)"

# flip does not accept --run (that is borrow's adhoc separator); rc 2, not
# silently treated as a target.
tum flip --run echo hi >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "flip --run: exits 2 (not a flip target)"
out_fr="$(tum flip --run echo hi 2>&1)"
assert_contains "$out_fr" "--run is not accepted" "flip --run: standard rejection message"
tum flip --bogus >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "flip --bogus: exits 2 (unknown option rejected)"
