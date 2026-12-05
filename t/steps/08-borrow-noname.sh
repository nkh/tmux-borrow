#!/usr/bin/env bash
# t/steps/08-borrow-noname.sh — Step 2.5: no-name tum borrow (chooser over all defs).
# With no argument, `tum borrow` opens the chooser over every utility/layout
# definition. An uninstantiated pick creates+borrow; an instantiated pick borrows
# the existing instance (resolution reuses a hidden one). cmd_borrow --run no-name always
# creates a fresh POOL instance per pick (issue 6: `tum borrow --new` is pool by default).
# Run:  make test-08-borrow-noname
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

plan "08 — no-name tum borrow (chooser over all definitions)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\nslot: 2\n' > "$XDG/tum/log-tail.util"
tum_ensure_hidden

S="s08$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$host"

errf="$(mktemp)"

# peek the no-name list (invalid choice cancels but prints the list to stderr)
rc=0; printf '0\n' | cmd_borrow >/dev/null 2>"$errf" || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "no-name borrow with no pick exits non-zero"; else fail "no-name cancel should exit non-zero"; fi
assert_contains "$(cat "$errf")" "simple"   "no-name list includes simple"
assert_contains "$(cat "$errf")" "log-tail" "no-name list includes log-tail"
# the number for "simple" in the list (bash globs alphabetically, so this is robust)
simplenum="$(sed -n 's/^\([0-9][0-9]*\)) simple$/\1/p' "$errf" | head -1)"

# Part A: no instances → pick "simple" → create + borrow
p1="$(printf '%s\n' "$simplenum" | cmd_borrow 2>/dev/null)"
assert_match "$p1" '^%[0-9]+$' "no-name pick created a pane"
assert_eq "simple" "$(tum_state_get "$p1" util)" "picked simple (uninstantiated → created)"
assert_eq "$host"  "$(tum_state_get "$p1" host)" "bound to host"

# Part B: hide p1; no-name pick "simple" → borrow the EXISTING instance (not create)
_tm_move "$p1" "$(tum_hidden_session):"; tum_state_set "$p1" host ""
p2="$(printf '%s\n' "$simplenum" | cmd_borrow 2>/dev/null)"
assert_eq "$p1" "$p2" "no-name pick of an instantiated utility borrows the existing instance"
assert_eq "$host" "$(tum_state_get "$p2" host)" "existing instance re-bound to host"
assert_eq "sleep" "$(_tm display-message -p -t "$p2" '#{pane_current_command}')" "still running (moved, not restarted)"

# Part C: cmd_borrow --run no-name → always create a fresh owned instance (even though one is hidden)
p3="$(printf '%s\n' "$simplenum" | cmd_borrow --run 2>/dev/null)"
if [[ "$p3" != "$p2" ]]; then ok "tum borrow --run no-name created a FRESH instance (not reused)"; else fail "tum borrow --run no-name reused an instance"; fi
assert_eq "" "$(tum_state_get "$p3" home)" "tum borrow --run no-name: pool (home empty)"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG" "$errf"
