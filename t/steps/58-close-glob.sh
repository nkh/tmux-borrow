#!/usr/bin/env bash
# t/steps/58-close-glob.sh — Step 12 (0.9.0): close rewrite (globs, --session, --orphans).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "58 — close rewrite (globs, --session, --orphans)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
printf 'command: sleep\nargs: 1000\nslot: 3\n' > "$XDG/tum/tail.util"
S="s58$$"
_tm new-session -d -s "$S" -x 140 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# borrow three utilities, namespace two of them
p_top="$(cmd_borrow top)";   tum_state_set "$p_top" layout "dev:"
p_logs="$(cmd_borrow logs)"; tum_state_set "$p_logs" layout "dev:"
p_tail="$(cmd_borrow tail)"
# dev:top, dev:logs, tail

# --- A. glob + --all closes matching names directly (dev:* matches dev:top + dev:logs;
#     without --all, >1 match would open a multi-select picker) ---
out="$(tum close 'dev:*' --all 2>&1)"
assert_contains "$out" "closed 2 panes" "A: glob dev:* --all closed 2 panes"
allhost_check="$(_tm list-panes -a -F '#{@tum-util}' | grep -c 'top')"
assert_eq 0 "$allhost_check" "A: dev:top gone"
_tm list-panes -a -F '#{@tum-util}' | grep -qx logs && fail "A: dev:logs still present" || ok "A: dev:logs gone"
# tail survives
_tm list-panes -a -F '#{@tum-util}' | grep -qx tail && ok "A: tail survives the dev:* glob" || fail "A: tail was closed"

# --- B. bare name glob closes one (tail) ---
out2="$(tum close tail 2>&1)"
assert_contains "$out2" "closed 1 pane" "B: bare name closed 1 pane"
_tm list-panes -a -F '#{@tum-util}' | grep -qx tail && fail "B: tail still present" || ok "B: tail gone"

# --- C. --session toggle (literal) errors ---
tum close --session toggle >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "C: --session toggle errors"

# --- D. --orphans kills panes whose host is dead ---
p_orph="$(cmd_borrow top)"; tum_state_set "$p_orph" host "%999999"   # fake dead host
_tm list-panes -a -F '#{@tum-util}' | grep -qx top && ok "D: orphan pane exists before --orphans" || fail "D: orphan not created"
out3="$(tum close --orphans 2>&1)"
assert_contains "$out3" "closed 1 orphan" "D: --orphans closed the orphan"
_tm list-panes -a -F '#{@tum-util}' | grep -qx top && fail "D: orphan still present" || ok "D: orphan gone"

# --- E. --orphans with no orphans -> silent (0.10.0: was "no orphans"), non-zero ---
out4="$(tum close --orphans 2>&1)"; rc4=$?
assert_eq "" "$out4" "E: no-orphans is silent (no 'no orphans' noise)"
[[ $rc4 -ne 0 ]] && ok "E: no-orphans exits non-zero (rc=$rc4)" || fail "E: no-orphans should exit non-zero"

# --- F. --session X filters to a stash session ---
# park a pane into a named lot, then close --session that lot
p_s="$(cmd_borrow logs)"; tum_state_set "$p_s" session "tum-close-test"
out5="$(tum close --session tum-close-test 2>&1)"
assert_contains "$out5" "closed 1 pane" "F: --session closed the pane in that lot"
_tm list-panes -a -F '#{@tum-util}' | grep -qx logs && fail "F: session pane still present" || ok "F: session pane gone"

# --- G. nothing matched -> message, non-zero ---
out6="$(tum close zzzNoSuch 2>&1)"; rc6=$?
assert_contains "$out6" "nothing matched" "G: nothing-matched message"
[[ $rc6 -ne 0 ]] && ok "G: nothing-matched exits non-zero" || fail "G: nothing-matched should exit non-zero"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
