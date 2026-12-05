#!/usr/bin/env bash
# t/steps/61-position-multi.sh — Step 15 (0.9.0): tum position multi-target.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "61 — tum position multi-target"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
S="s61$$"
_tm new-session -d -s "$S" -x 160 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# borrow two utilities; namespace one
p_top="$(cmd_borrow top)";   tum_state_set "$p_top" layout "dev:"
p_logs="$(cmd_borrow logs)"

# --- A. single target by name repositions ---
out="$(tum position left top 2>&1)"
assert_eq "$p_top" "$(printf '%s' "$out" | head -1)" "A: position left top returns the pane"
# top should now be on the left of host (its pane_left < host's pane_left)
tl="$(_tm display-message -p -t "$p_top" '#{pane_left}')"
hl="$(_tm display-message -p -t "$host" '#{pane_left}')"
[[ "$tl" -lt "$hl" ]] && ok "A: top is left of host (tl=$tl hl=$hl)" || fail "A: top not left (tl=$tl hl=$hl)"

# --- B. ns:util target repositions the namespaced pane ---
out2="$(tum position right dev:top 2>&1)"
assert_eq "$p_top" "$(printf '%s' "$out2" | head -1)" "B: position dev:top returns the pane"
# top back on the right (its pane_left > host's pane_left)
tl="$(_tm display-message -p -t "$p_top" '#{pane_left}')"
hl="$(_tm display-message -p -t "$host" '#{pane_left}')"
[[ "$tl" -gt "$hl" ]] && ok "B: dev:top is right of host (tl=$tl hl=$hl)" || fail "B: dev:top not right (tl=$tl hl=$hl)"

# --- C. multi-target: reposition two panes at once ---
out3="$(tum position bottom top logs 2>&1)"
assert_contains "$out3" "$p_top"  "C: multi-target lists top"
assert_contains "$out3" "$p_logs" "C: multi-target lists logs"
# both should be below the host (pane_top > host's pane_top)
tt="$(_tm display-message -p -t "$p_top" '#{pane_top}')"
lt="$(_tm display-message -p -t "$p_logs" '#{pane_top}')"
ht="$(_tm display-message -p -t "$host" '#{pane_top}')"
[[ "$tt" -gt "$ht" ]] && ok "C: top below host (tt=$tt ht=$ht)" || fail "C: top not below (tt=$tt ht=$ht)"
[[ "$lt" -gt "$ht" ]] && ok "C: logs below host (lt=$lt ht=$ht)" || fail "C: logs not below (lt=$lt ht=$ht)"

# --- D. no target -> repositions the focused/target pane (single shown) ---
# pin the managed pane as the current pane so tum_target resolves it directly
export TUM_TARGET_PANE="$p_logs"
out4="$(tum position right 2>&1)"
assert_eq "$p_logs" "$(printf '%s' "$out4" | head -1)" "D: bare position repositions the target pane"

# --- E. unknown target errors cleanly ---
tum position right zzzNoSuch >/dev/null 2>&1; rc=$?
[[ $rc -ne 0 ]] && ok "E: unknown target errors (rc=$rc)" || fail "E: unknown target should error"

# --- F. bad side errors with usage ---
tum position sideways top >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "F: bad side -> usage error (rc=2)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
