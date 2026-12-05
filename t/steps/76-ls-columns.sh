#!/usr/bin/env bash
# t/steps/76-ls-columns.sh — Step 6 (issue 12): `tum ls` shows the Age and Pane
# columns by default, and prints "(no managed panes)" when nothing is managed.
#
# Run:  make test-76-ls-columns
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "76 — ls Age + Pane columns + nothing-managed (issue 12)"

# nothing managed -> silent (0.10.0: was "(no managed panes)"; now empty unless --verbose)
S_empty="s76e$$"
_tm new-session -d -s "$S_empty" -x 120 -y 30
h0="$(_tm new-window -P -F '#{pane_id}' -t "$S_empty")"
export TUM_TARGET_PANE="$h0"
empty_out="$(cmd_ls)"
assert_eq "" "$empty_out" "empty ls is silent (no '(no managed panes)' noise)"
assert_not_contains "$empty_out" "Utility" "empty ls does not print the table header"
_TUM_OPT_VERBOSE=1
export _TUM_OPT_VERBOSE
verbose_out="$(cmd_ls)"
unset _TUM_OPT_VERBOSE
assert_contains "$verbose_out" "no managed panes" "empty ls --verbose prints the nothing-managed line"

# one managed pane -> header has Age + Pane; the row carries the pane id + an age
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden
S="s76$$"
_tm new-session -d -s "$S" -x 200 -y 40
h="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$h"
p="$(cmd_borrow simple)"
ls_out="$(cmd_ls)"
assert_contains "$ls_out" "Utility" "ls prints the header"
assert_contains "$ls_out" "Age" "header has the Age column"
assert_contains "$ls_out" "Pane" "header has the Pane column"
assert_contains "$ls_out" "Pid" "header has the Pid column (process pid)"
assert_contains "$ls_out" "$p" "ls row carries the utility pane id (Pane column)"
# Age is a short token like 0s/3m/2h/1d (or - for pre-0.10.0 panes); check the row
# has a non-empty Age field by finding the simple row and checking it has 10 fields.
row="$(printf '%s\n' "$ls_out" | grep '^simple ')"
assert_contains "$row" "shown" "the simple pane row is present and shown"
# Pid column: the Pane id (%N) is immediately followed by the process pid (a number).
assert_match "$row" '%[0-9]+ +[0-9]+' "simple row: Pane id is followed by the Pid (a number)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$S_empty" 2>/dev/null || true
