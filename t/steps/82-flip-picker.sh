#!/usr/bin/env bash
# t/steps/82-flip-picker.sh — issue 11: a name matching several panes opens a
# picker (not an "ambiguous" error), and the picker shows the ls row
# ("util (state, slot)"), not a bare pane id. The internal fallback returns the
# pane id (field 1) so the caller gets a clean id either way.
#
# Run:  make test-82-flip-picker
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "82 — flip multi-match opens a picker showing the ls row (issue 11)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/alpha.util"
tum_ensure_hidden
S="s82$$"
_tm new-session -d -s "$S" -x 160 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$host"

# two distinct host windows, each with a shown 'alpha' (so 'alpha' multi-matches)
h1="$host"
a1="$(cmd_borrow alpha)"
h2="$(_tm new-window -P -F '#{pane_id}' -t "$S")"; export TUM_TARGET_PANE="$h2"
a2="$(cmd_borrow alpha)"
assert_match "$a1" '^%[0-9]+$' "first alpha created"
assert_match "$a2" '^%[0-9]+$' "second alpha created"

# flip alpha -> multi-match -> picker; feed 1. The picker lists the ls row.
export TUM_TARGET_PANE="$h1"
errf="$(mktemp)"
picked="$(printf '1\n' | cmd_flip alpha 2>"$errf")"
rc=$?
assert_eq 0 "$rc" "multi-match flip exits 0 (picker, not an error)"
# the picker printed the full tum ls row to stderr (PICK-2: util + Type + State
# columns, not the old "util (state, slot)" label)
_ef="$(cat "$errf")"
assert_contains "$_ef" 'alpha' "picker label carries the utility name"
assert_contains "$_ef" 'shown' "picker label carries the State column"
assert_contains "$_ef" 'pool'  "picker label carries the Type column (full ls row)"
# the picked value is a clean pane id (field 1), not "pane_id\tlabel"
assert_match "$picked" '^%[0-9]+$' "picker returns a clean pane id (field 1)"

rm -rf "$XDG" "$errf"
_tm kill-session -t "$S" 2>/dev/null || true
