#!/usr/bin/env bash
# t/steps/67-dry-run.sh — Step 21 (0.9.0): --dry-run.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "67 — --dry-run (print commands, skip writes)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
S="s67$$"
_tm new-session -d -s "$S" -x 140 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- A. --dry-run on borrow prints tmux commands to stderr, creates nothing ---
err="$(mktemp)"
before="$(_tm list-panes -a -F '#{@tum-util}' | grep -c '^top$')"
_TUM_OPT_DRY_RUN=1 cmd_borrow top >/dev/null 2>"$err"
after="$(_tm list-panes -a -F '#{@tum-util}' | grep -c '^top$')"
assert_eq "$before" "$after" "A: dry-run created no top pane (before=$before after=$after)"
# the stderr trace mentions dry-run and the split-window / set-option that borrow would run
assert_contains "$(cat "$err")" "(dry-run)" "A: dry-run banner in stderr"
assert_contains "$(cat "$err")" "split-window" "A: dry-run shows the split-window"
assert_contains "$(cat "$err")" "set-option" "A: dry-run shows the set-option (@tum-*)"
rm -f "$err"

# --- B. reads still execute under dry-run (list-panes works) ---
out="$(_TUM_OPT_DRY_RUN=1 _tm list-panes -a -F '#{pane_id}' 2>/dev/null)"
assert_contains "$out" "$host" "B: list-panes still returns data under dry-run"

# --- C. a write under dry-run is skipped (kill-pane does nothing) ---
# borrow a real pane first (no dry-run), then try to dry-run-kill it
real="$(cmd_borrow top)"
_TUM_OPT_DRY_RUN=1 _tm kill-pane -t "$real" 2>/dev/null
# the pane still exists
if _tm list-panes -a -F '#{pane_id}' | grep -qx "$real"; then ok "C: dry-run kill-pane skipped (pane survives)"; else fail "C: dry-run killed the pane"; fi

# --- D. dry-run off (default) actually executes ---
_TUM_OPT_DRY_RUN=0 _tm kill-pane -t "$real" 2>/dev/null
if ! _tm list-panes -a -F '#{pane_id}' | grep -qx "$real"; then ok "D: real kill-pane works without dry-run"; else fail "D: pane survived a real kill"; fi

# --- E. --dry-run is a real global flag the dispatcher strips ---
err2="$(mktemp)"
tum --dry-run borrow top >/dev/null 2>"$err2"
assert_contains "$(cat "$err2")" "(dry-run)" "E: tum --dry-run borrow traces"
rm -f "$err2"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
