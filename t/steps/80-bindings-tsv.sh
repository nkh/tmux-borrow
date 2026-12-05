#!/usr/bin/env bash
# t/steps/80-bindings-tsv.sh — `tum bindings` reads tum-bindings.conf (the same
# source as the keymap) and prints the table to stdout. It no
# longer generates or reads tum-bindings.tsv (the old pickable-list format) —
# bindings is a read-only list now, not a popup that runs a binding.
#
# Run:  make test-80-bindings-tsv
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "80 — tum bindings reads tum-bindings.conf (no TSV)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
S="s80$$"
_tm new-session -d -s "$S" -x 120 -y 30
h="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$h"

# the config dir starts without a TSV (and bindings must NOT create one)
if [[ -f "$XDG/tum/tum-bindings.tsv" ]]; then fail "config dir unexpectedly has the TSV"; else ok "config dir starts without the TSV"; fi

# `tum bindings` (default) + `--list` (deprecated alias) both print the table
# from tum-bindings.conf to stdout — same source as `tum bindings`.
rc=0; out="$(cmd_bindings 2>/dev/null)" || rc=$?
assert_eq 0 "$rc" "tum bindings exits 0"
assert_contains "$out" "tum-root" "bindings prints the tum-root table"
assert_contains "$out" "tum borrow" "bindings prints the borrow binding (from tum-bindings.conf)"
rc=0; lst="$(cmd_bindings --list 2>/dev/null)" || rc=$?
assert_eq 0 "$rc" "tum bindings --list exits 0 (deprecated alias for the default)"
assert_eq "$out" "$lst" "bindings --list is identical to the default (stdout)"

# bindings must NOT generate a TSV in the config dir (it reads the .conf now)
if [[ -f "$XDG/tum/tum-bindings.tsv" ]]; then fail "bindings generated a TSV (it should read tum-bindings.conf)"; else ok "bindings did not generate a TSV"; fi

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
