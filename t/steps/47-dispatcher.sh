#!/usr/bin/env bash
# t/steps/47-dispatcher.sh — Step 1 (0.9.0): dispatcher foundation.
# Verifies the global-option parser, _tum_getopt, _tum_target_resolve stub, and
# the TUM_DEBUG trace in _tm. Mostly pure (no tmux server) so it is fast; the
# TUM_DEBUG trace uses a stubbed TUM_TMUX so no real tmux is needed.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "47 — dispatcher foundation (global options, getopt, debug trace)"

# --- A. _tum_reset_globals clears every global ---
_tum_opt_position=left  # leftover
_tum_reset_globals
assert_eq ''      "$_TUM_OPT_POSITION"   "A: reset position"
assert_eq 0       "$_TUM_OPT_NO_POPUP"   "A: reset no-popup"
assert_eq ''      "$_TUM_OPT_POPUP_SIZE" "A: reset popup-size"
assert_eq 0       "$_TUM_OPT_PICKER"     "A: reset picker"
assert_eq ''      "$_TUM_OPT_SESSION"    "A: reset session"
assert_eq auto     "$_TUM_OPT_COLOR"      "A: reset color"
assert_eq 0       "$_TUM_OPT_DRY_RUN"    "A: reset dry-run"

# --- B. _tum_parse_global_opts strips leading globals, leaves the rest ---
_tum_reset_globals
_tum_parse_global_opts --position left --no-popup ls
assert_eq 'left' "$_TUM_OPT_POSITION"   "B: position stored"
assert_eq 1      "$_TUM_OPT_NO_POPUP"   "B: no-popup stored"
assert_eq 'ls'   "${_TUM_GOPT_REST[0]}" "B: command remains"

# --- C. every value-taking global stores its value ---
_tum_reset_globals
_tum_parse_global_opts --popup-size 90x80 --session dev --color --dry-run --picker borrow X
assert_eq '90x80' "$_TUM_OPT_POPUP_SIZE" "C: popup-size stored"
assert_eq 'dev'   "$_TUM_OPT_SESSION"    "C: session stored"
assert_eq always   "$_TUM_OPT_COLOR"      "C: color stored"
assert_eq 1       "$_TUM_OPT_DRY_RUN"    "C: dry-run stored"
assert_eq 1       "$_TUM_OPT_PICKER"     "C: picker stored"
assert_eq 'borrow' "${_TUM_GOPT_REST[0]}" "C: command after globals"
assert_eq 'X'      "${_TUM_GOPT_REST[1]}" "C: arg after command"

# --- D. a missing value errors with rc 2 ---
_tum_reset_globals
_tum_parse_global_opts --position 2>/dev/null; rc=$?
assert_eq 2 "$rc" "D: --position without value errors"

# --- E. _tum_getopt parses flags and value options ---
# spec: new:n:arg (takes value), session:s:arg (takes value), all::0 (flag)
_tum_getopt "new:n:arg session:s:arg all::0" --new foo --session bar --all baz
assert_eq 'foo'   "${_TUM_GO_VAL[new]:-}"     "E: value new"
assert_eq 'bar'   "${_TUM_GO_VAL[session]:-}" "E: value session"
assert_eq 1       "${_TUM_GO_FLAG[all]:-0}"   "E: flag all set"
assert_eq 'baz'   "${_TUM_GO_ARGS[0]:-}"      "E: positional baz (only one)"

# --- F. _tum_getopt short option maps to long ---
_tum_getopt "new:n:arg" -n quick
assert_eq 'quick' "${_TUM_GO_VAL[new]:-}" "F: short -n maps to new"

# --- G. TUM_DEBUG traces the tmux command to stderr (stubbed tmux) ---
trace="$(mktemp)"
TUM_DEBUG=1 TUM_TMUX=/bin/true TUM_SOCKET='' _tm list-sessions 2>"$trace"
assert_contains "$(cat "$trace")" 'tum+ tmux list-sessions' "G: TUM_DEBUG trace to stderr"
rm -f "$trace"

# --- H. TUM_DEBUG off -> no trace ---
trace="$(mktemp)"
TUM_TMUX=/bin/true TUM_SOCKET='' _tm list-sessions 2>"$trace"
assert_eq '' "$(cat "$trace")" "H: no trace when TUM_DEBUG unset"
rm -f "$trace"

# --- I. dispatcher strips leading globals and sets them (via tum entry) ---
_tum_reset_globals
tum --picker --no-popup --help 2>/dev/null || true   # --help path, but globals already parsed
assert_eq 1 "$_TUM_OPT_PICKER"   "I: dispatcher parsed --picker"
assert_eq 1 "$_TUM_OPT_NO_POPUP" "I: dispatcher parsed --no-popup"
