#!/usr/bin/env bash
# t/steps/141-adopt-roundtrip.sh — geometry rework U4 (bug 1): adopt a pane,
# hide it, flip it back — the pane returns to the exact pre-adoption spot
# (same side, same size). Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "141 — adopt round-trip preserves placement (U4)"
S="s141$$"
_tm new-session -d -s "$S" -x 200 -y 50
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
sleep 0.3
V="$(_tm split-window -h -b -d -P -F '#{pane_id}' -t "$host")"; sleep 0.2
_tm resize-pane -t "$V" -x 40
geom0="$(_tm display-message -p -t "$V" '#{pane_width}x#{pane_height}')"
pl0="$(_tm display-message -p -t "$V" '#{pane_left}')"
export TUM_TARGET_PANE="$V"
cmd_adopt myutil >/dev/null
assert_eq "left" "$(tum_state_get "$V" position)" "adopt stamped the side (left)"
tum hide >/dev/null
export TUM_TARGET_PANE="$host"
cmd_flip myutil >/dev/null 2>&1
geom1="$(_tm display-message -p -t "$V" '#{pane_width}x#{pane_height}')"
assert_eq "$geom0" "$geom1" "adopted pane returns at its recorded size"
pl1="$(_tm display-message -p -t "$V" '#{pane_left}')"
hl="$(_tm display-message -p -t "$host" '#{pane_left}')"
[[ "$pl1" -lt "$hl" ]] && ok "returns on the same side (left of host)" || fail "side lost (pl=$pl1 host=$hl)"
_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
