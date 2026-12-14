#!/usr/bin/env bash
# t/steps/80-bindings-tsv.sh — the live/reference split for `tum bindings`.
# The DEFAULT listing is LIVE (what tmux list-keys reports on this server);
# --reference shows the suggested keymap from the shipped TSV. bindings never
# generates a TSV in the config dir (the perl `_bindings_tsv` legacy path did;
# the bash one must not regress that way either).
#
# Run:  make test-80-bindings-tsv
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "80 — tum bindings: live default vs. --reference (no TSV in config dir)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
S="s80$$"
_tm new-session -d -s "$S" -x 120 -y 30
h="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$h"

# the config dir starts without a TSV (and bindings must NOT create one)
if [[ -f "$XDG/tum/tum-bindings.tsv" ]]; then fail "config dir unexpectedly has the TSV"; else ok "config dir starts without the TSV"; fi

# --- L1: with nothing registered, the live view says so and hints ---
"$HERE/../scripts/tum-register-bindings" --unregister >/dev/null 2>&1
rc=0; out="$(cmd_bindings 2>/dev/null)" || rc=$?
assert_eq 0 "$rc" "tum bindings exits 0 (empty server)"
assert_contains "$out" "0 binding(s) registered" "live view: empty server counts 0"
assert_contains "$out" "tum-register-bindings" "live view: empty state points at the register script"

# --- L2: register the defaults; the live view reports the real state ---
"$HERE/../scripts/tum-register-bindings" --defaults >/dev/null 2>&1
rc=0; out="$(cmd_bindings 2>/dev/null)" || rc=$?
assert_eq 0 "$rc" "tum bindings exits 0"
assert_contains "$out" "REGISTERED on this server" "live view: header says (live)"
assert_contains "$out" "75 binding(s) registered" "live view: the full suggested map registered"
assert_contains "$out" "tum-root" "bindings prints the tum-root table"
assert_contains "$out" "tum borrow" "bindings prints the borrow command"
assert_contains "$out" "chooser" "bindings shows descriptions (not just commands)"
assert_contains "$out" "After <prefix> t" "bindings shows the entry paths"
assert_contains "$out" "flip-flop" "bindings describes the H flip-flop entry"
rc=0; lst="$(cmd_bindings --list 2>/dev/null)" || rc=$?
assert_eq 0 "$rc" "tum bindings --list exits 0 (deprecated alias for the default)"
assert_eq "$out" "$lst" "bindings --list is identical to the default (stdout)"

# --- L3: --reference is the suggested keymap, independent of the live one ---
ref="$(cmd_bindings --reference 2>/dev/null)"
assert_contains "$ref" "SUGGESTED keymap" "--reference: header says SUGGESTED"
assert_contains "$ref" "tum-register-bindings" "--reference footer points at the register script"
assert_not_contains "$ref" "REGISTERED on this server" "--reference does not claim to be live"

# bindings must NOT generate a TSV in the config dir (the perl legacy did)
if [[ -f "$XDG/tum/tum-bindings.tsv" ]]; then fail "bindings generated a TSV (it must not)"; else ok "bindings did not generate a TSV"; fi

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
