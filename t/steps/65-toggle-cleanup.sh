#!/usr/bin/env bash
# t/steps/65-toggle-cleanup.sh — Step 19 (0.9.0): toggle session cleanup pass.
# A tum-toggle-* lot whose host pane is dead is reaped on `tum ls` AND on
# `tum close --orphans` (Q-P5.10: A and B).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "65 — toggle session cleanup (ls + close --orphans)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"

# --- A. `tum ls` reaps a dead-host toggle lot ---
S="s65a$$"
_tm new-session -d -s "$S" -x 140 -y 40
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$hostA"
cmd_toggle top >/dev/null           # creates tum-toggle-<hostA>
cmd_toggle >/dev/null               # hide it (parks in the toggle lot)
lotA="tum-toggle-${hostA#%}"
assert_eq "1" "$(_tm show-options -v -t "$lotA" @tum-managed 2>/dev/null)" "A: toggle lot exists and is managed"
# kill the host window (host pane dies); the toggle lot is now orphaned
_tm kill-window -t "$hostA" 2>/dev/null || true
# the lot still exists before the ls hook
_tm has-session -t "$lotA" 2>/dev/null && ok "A: orphaned toggle lot present before ls" || fail "A: lot gone too early"
cmd_ls >/dev/null 2>&1               # the ls hook reaps dead-host lots
if ! _tm has-session -t "$lotA" 2>/dev/null; then ok "A: ls reaped the dead-host toggle lot"; else fail "A: ls did not reap the lot"; fi
_tm kill-session -t "$S" 2>/dev/null || true

# --- B. `tum close --orphans` also reaps a dead-host toggle lot ---
S2="s65b$$"
_tm new-session -d -s "$S2" -x 140 -y 40
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S2" -n w)"
export TUM_TARGET_PANE="$hostB"
cmd_toggle top >/dev/null
cmd_toggle >/dev/null               # park in the toggle lot
lotB="tum-toggle-${hostB#%}"
_tm kill-window -t "$hostB" 2>/dev/null || true
_tm has-session -t "$lotB" 2>/dev/null && ok "B: orphaned toggle lot present before close --orphans" || fail "B: lot gone too early"
tum close --orphans >/dev/null 2>&1
if ! _tm has-session -t "$lotB" 2>/dev/null; then ok "B: close --orphans reaped the dead-host toggle lot"; else fail "B: close --orphans did not reap the lot"; fi
_tm kill-session -t "$S2" 2>/dev/null || true

# --- C. a live-host toggle lot is NOT reaped by ls ---
S3="s65c$$"
_tm new-session -d -s "$S3" -x 140 -y 40
hostC="$(_tm new-window -P -F '#{pane_id}' -t "$S3" -n w)"
export TUM_TARGET_PANE="$hostC"
cmd_toggle top >/dev/null
cmd_toggle >/dev/null
lotC="tum-toggle-${hostC#%}"
cmd_ls >/dev/null 2>&1
if _tm has-session -t "$lotC" 2>/dev/null; then ok "C: live-host toggle lot survives ls"; else fail "C: live-host lot was wrongly reaped"; fi
_tm kill-session -t "$S3" 2>/dev/null || true

rm -rf "$XDG"
