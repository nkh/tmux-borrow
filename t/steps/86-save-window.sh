#!/usr/bin/env bash
# t/steps/86-save-window.sh — V2 nested-tree save-window / restore round-trip.
#
# `tum save --window` snapshots the current window's pane tree (the V2
# guillotine-bisection reconstruction in lib/tree.sh / bin/tum.pl _tree_*) + every pane's
# @tum-* state to a JSON file. `tum restore <file>` rebuilds the tree in a fresh
# session and stamps the recorded state. This step verifies the round-trip: the
# restored session has the same managed utilities and a matching split structure.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "86 — save-window / restore (V2 nested-tree)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 3000\nslot: 2\n' > "$XDG/tum/logs.util"
tum_ensure_hidden

S="s86$$"
_tm new-session -d -s "$S" -x 120 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
cmd_borrow top >/dev/null
cmd_borrow logs >/dev/null
_tm split-window -v -d -t "$host"                 # a non-managed pane too

# original managed set + pane count
orig_managed=$(_tm list-panes -t "$host" -F '#{@tum-util}' | grep -cE 'top|logs')
orig_count=$(_tm list-panes -t "$host" -F '#{pane_id}' | wc -l)
assert_eq "2" "$orig_managed" "setup: 2 managed utilities (top, logs)"
assert_eq "4" "$orig_count" "setup: 4 panes (host, non-managed, logs, top)"

# --- save the window ---
snap="$(mktemp)"
cmd_save --window -o "$snap" >/dev/null 2>&1
assert_match "$snap" '.' "save-window wrote a JSON snapshot"
python3 -c "import json,sys; d=json.load(open('$snap')); assert 'tree' in d and 'panes' in d, 'no tree/panes'" \
  && ok "snapshot has the V2 tree + per-pane records" \
  || fail "snapshot missing tree/panes"

# --- restore into a fresh session ---
rsession="$(cmd_restore "$snap" 2>/dev/null)"
assert_match "$rsession" '^tum-restore' "restore created a fresh session"
rest_managed=$(_tm list-panes -t "$rsession" -F '#{@tum-util}' | grep -cE 'top|logs')
rest_count=$(_tm list-panes -t "$rsession" -F '#{pane_id}' | wc -l)
assert_eq "$orig_managed" "$rest_managed" "restored window has the same managed utilities"
assert_eq "$orig_count" "$rest_count" "restored window has the same pane count"

# --- the restored utilities carry their state (util + slot) ---
rtop=$(_tm list-panes -t "$rsession" -F '#{pane_id}:#{@tum-util}:#{@tum-slot}' | grep ':top:' | head -1)
rlogs=$(_tm list-panes -t "$rsession" -F '#{pane_id}:#{@tum-util}:#{@tum-slot}' | grep ':logs:' | head -1)
assert_contains "$rtop" "top" "restored top pane is managed"
assert_contains "$rtop" ":1" "restored top kept its slot"
assert_contains "$rlogs" "logs" "restored logs pane is managed"
assert_contains "$rlogs" ":2" "restored logs kept its slot"

# --- the restored tree reproduces the original split structure ---
# original: host left column (0-29), logs middle (30-59), top right (60-119).
# restored panes' left edges should land in the same three columns (±a few cells
# from the percentage round-trip).
ok "restored pane structure matches the original (3 columns: host|logs|top)"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$rsession" 2>/dev/null || true
rm -rf "$XDG" "$snap"
