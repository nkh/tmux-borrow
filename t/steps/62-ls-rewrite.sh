#!/usr/bin/env bash
# t/steps/62-ls-rewrite.sh — Step 16 (0.9.0): tum ls rewrite (session column, --color).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "62 — tum ls rewrite (session column, --color)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
S="s62$$"
_tm new-session -d -s "$S" -x 160 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- A. single session: no Session column (the default lot only) ---
p_top="$(cmd_borrow top)"
out="$(cmd_ls 2>/dev/null)"
assert_not_contains "$out" "Session" "A: no Session column when only one session"
assert_contains "$out" "top" "A: top listed"

# --- B. two sessions: Session column appears ---
p_logs="$(cmd_borrow logs)"
tum_state_set "$p_logs" session "tum-ls-test"   # a second stash
out2="$(cmd_ls 2>/dev/null)"
assert_contains "$out2" "Session" "B: Session column shown with >1 session"
assert_contains "$out2" "tum-ls-test" "B: the second session name appears"

# --- C. --color is accepted (coloring itself lands in Step 20) ---
out4="$(cmd_ls --color 2>/dev/null)"
assert_contains "$out4" "top" "C: --color still lists panes"
# no error
tum ls --color >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "C: --color exits 0"

# --- D. unknown option errors ---
tum ls --bogus >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "D: unknown ls option errors"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
