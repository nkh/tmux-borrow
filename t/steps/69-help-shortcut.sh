#!/usr/bin/env bash
# t/steps/69-help-shortcut.sh — Step 23 (0.9.0): tum help shortcut.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "69 — tum help shortcut"

# --- A. `tum help` (no arg) -> command index (same as `tum --help`) ---
out="$(tum help 2>&1)"
assert_contains "$out" "borrow" "A: help index lists borrow"
# The no-arg index carries no banner or footer (removed: the header
# "tum — borrow, reuse, ..." and the footer "Run: tum <command> --help"
# plus their flanking blank lines). The index is just the command list.
assert_not_contains "$out" "Run: tum <command> --help" "A: help index has no footer"
assert_not_contains "$out" "flip-flop utility panes" "A: help index has no banner"
assert_not_contains "$out" "for a synopsis" "A: help index has no synopsis hint"

# --- B. `tum help <command>` -> same as `tum <command> --help` ---
out_h="$(tum help borrow 2>&1)"
out_d="$(tum borrow --help 2>&1)"
assert_eq "$out_d" "$out_h" "B: 'help borrow' == 'borrow --help'"

# --- C. `tum help <prefix>` resolves via the trie ---
out_p="$(tum help bo 2>&1)"
assert_contains "$out_p" "borrow" "C: 'help bo' resolves to borrow"

# --- D. `tum help` on an unknown command errors ---
tum help zzzNoSuch >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "D: help unknown -> rc 2"
out_u="$(tum help zzzNoSuch 2>&1)"
assert_contains "$out_u" "unknown command" "D: help unknown message"

# --- E. `tum help` on an ambiguous prefix lists candidates ---
tum help c >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "E: help ambiguous -> rc 2"
out_a="$(tum help c 2>&1)"
assert_contains "$out_a" "ambiguous" "E: help ambiguous message"

# --- F. help works for the new commands too ---
out_c="$(tum help complete 2>&1)"
assert_contains "$out_c" "complete" "F: help complete works"
