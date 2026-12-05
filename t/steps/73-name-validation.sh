#!/usr/bin/env bash
# t/steps/73-name-validation.sh — F11: utility/slot/session/--set name validation.
# Names that would corrupt the scan string or the public `tum:field=value;`
# format are rejected before they are stamped onto @tum-* options: control
# chars (incl. the unit separator _tum_scan_record splits on) and ';'/'='.
# Run:  make test-73-name-validation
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
plan "73 — name validation (F11)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"

mkhost() { local S="s73${1}$$"; _tm new-session -d -s "$S" -x 100 -y 30; _tm new-window -P -F '#{pane_id}' -t "$S" -n w; }
killhost() { _tm kill-session -t "s73${1}$$" 2>/dev/null || true; }

# --- A. _tum_valid_name directly: rejects the dangerous characters ---
_tum_valid_name "a;b"  "name"; rc=$?; assert_eq 2 "$rc" "A: ';' rejected"
_tum_valid_name "a=b"  "name"; rc=$?; assert_eq 2 "$rc" "A: '=' rejected"
_tum_valid_name $'a\tb' "name"; rc=$?; assert_eq 2 "$rc" "A: tab rejected"
_tum_valid_name $'a\x1fb' "name"; rc=$?; assert_eq 2 "$rc" "A: unit separator rejected"
_tum_valid_name $'a\nb' "name"; rc=$?; assert_eq 2 "$rc" "A: newline rejected"
_tum_valid_name "simple" "name"; rc=$?; assert_eq 0 "$rc" "A: plain name accepted"
_tum_valid_name ""      "name"; rc=$?; assert_eq 0 "$rc" "A: empty (unset) accepted"

# --- B. cmd_borrow rejects a bad utility name (exit 2) ---
host="$(mkhost b)"; export TUM_TARGET_PANE="$host"
cmd_borrow "a;b" >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "B: borrow 'a;b' rejected (exit 2)"
out="$(cmd_borrow "a;b" 2>&1)"; assert_contains "$out" "invalid utility name" "B: standard message"
killhost b

# --- C. --tag with a bad slot is rejected ---
host="$(mkhost c)"; export TUM_TARGET_PANE="$host"
cmd_borrow simple --tag "x=y" >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "C: --tag 'x=y' rejected"
killhost c

# --- D. --set with a bad value is rejected ---
host="$(mkhost d)"; export TUM_TARGET_PANE="$host"
cmd_borrow simple --set "slot=1;2" >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "D: --set value '1;2' rejected"
killhost d

# --- E. --session with a bad value is rejected (global opt) ---
tum --session "a;b" close >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "E: --session 'a;b' rejected"
# and via a direct cmd_close call (per-command --session)
host="$(mkhost e)"; export TUM_TARGET_PANE="$host"
cmd_close --session "a=b" >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "E: close --session 'a=b' rejected"
killhost e

# --- F. cmd_tag rejects a bad tag (newtag) and a bad ref ---
host="$(mkhost f)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple)"
cmd_tag "s;1" >/dev/null 2>&1; rc=$?; assert_eq 2 "$rc" "F: tag 's;1' rejected"
cmd_tag "1" "na=me" >/dev/null 2>&1; rc=$?; assert_eq 2 "$rc" "F: newtag 'na=me' rejected"
killhost f

# --- G. a valid borrow still works (regression guard) ---
host="$(mkhost g)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple)"
assert_match "$pane" '^%[0-9]+$' "G: valid borrow still creates a pane"
assert_eq "simple" "$(tum_state_get "$pane" util)" "G: util=simple"
killhost g

rm -rf "$XDG"
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
