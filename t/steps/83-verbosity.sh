#!/usr/bin/env bash
# t/steps/83-verbosity.sh — Step 4 (D1/D3): result ids are silent at a tty,
# printed when stdout is a pipe (so `p=$(tum borrow ...)` works), with -v and
# --json overrides. cmd_check bad options return 2 (not exit 2).
#
# The "silent at a tty" branch cannot run in the harness (no tty), so this step
# locks the piped/scripted contract + the overrides + the exit-code fix.
#
# Run:  make test-83-verbosity
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "83 — verbosity: piped prints, --json/-v override; exit codes (D1/D3)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden
S="s83$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$host"

# default (piped) -> the pane id is printed (backward compat for $())
p="$(cmd_borrow simple 2>/dev/null)"
assert_match "$p" '^%[0-9]+$' "default: piped call returns the pane id"

# --json -> structured {"pane":"..."}
pj="$(_TUM_OPT_JSON=1 cmd_borrow simple 2>/dev/null)"
assert_match "$pj" '^\{"pane":"%[0-9]+"\}$' "--json prints {\"pane\":\"<id>\"}"

# -v via the dispatcher -> the pane id is printed (verbose always prints)
pv="$(tum -v borrow simple 2>/dev/null)"
assert_match "$pv" '^%[0-9]+$' "-v (via the dispatcher) returns the pane id"

# cmd_check bad option -> return 2 (a sourced function must not `exit 2`)
rc=0; cmd_check --no-such-option >/dev/null 2>&1 || rc=$?
assert_eq 2 "$rc" "cmd_check bad option returns 2 (not exit 2)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
