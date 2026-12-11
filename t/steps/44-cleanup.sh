#!/usr/bin/env bash
# t/steps/44-cleanup.sh — MERGE-1: tum check --cleanup / --dead (was 'tum cleanup').
#
# 'tum cleanup' is gone (MERGE-1). 'tum check --cleanup' re-homes an orphan
# (host dead, util alive) to the hidden session (host cleared, util preserved).
# 'tum check --dead' kills a dead pane (remain-on-exit) and wipes its state,
# honoring the exit policy. 'tum check' (no flag) stays the read-only report.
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
plan "44 — tum check --cleanup / --dead (MERGE-1; was tum cleanup)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
tum_ensure_hidden
S="s44$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- 'tum cleanup' is gone; --hidden is gone -------------------------------
tum cleanup >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "tum cleanup is gone (rc 2)"
tum check --hidden >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "tum check --hidden is gone (rc 2)"

# --- check --cleanup re-homes an orphan (host dead, util alive) -------------
S2="s44o$$"; _tm new-session -d -s "$S2" -x 120 -y 30
host2="$(_tm new-window -P -F '#{pane_id}' -t "$S2" -n w)"
export TUM_TARGET_PANE="$host2"
orb="$(cmd_borrow simple)"
_tm kill-pane -t "$host2"                    # orb is now an orphan
assert_contains "$(cmd_check 2>/dev/null)" "simple" "orphan listed before cleanup"
out="$(tum -v check --cleanup 2>&1)"
assert_contains "$out" "reaped 1" "check --cleanup reaped 1 pane"
assert_eq "" "$(tum_state_get "$orb" host)" "orphan host cleared (re-homed)"
assert_contains "$(_tm list-panes -a -F '#{pane_id}')" "$orb" "orphan still alive"
assert_eq "tum-hidden" "$(_tm display-message -p -t "$orb" '#{session_name}')" "orphan moved to hidden session"
cmd_check >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "no orphans remain after check --cleanup"

# --- check --dead reaps a dead pane (remain-on-exit) -----------------------
export TUM_TARGET_PANE="$host"
host_win="$(_tm display-message -p -t "$host" '#{window_id}')"
_tm set-option -t "$host_win" remain-on-exit on 2>/dev/null
dead="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host" 'sleep 0.1')"  # exits -> dead
sleep 0.4
tum_state_init "$dead" "deadutil" "$host" "" "9" "" "defined" "" ""
assert_eq "1" "$(_tm display-message -p -t "$dead" '#{pane_dead}' 2>/dev/null)" "pane is dead"
out2="$(tum -v check --dead 2>&1)"
assert_contains "$out2" "reaped 1" "check --dead reaped 1 pane"
assert_not_contains "$(_tm list-panes -a -F '#{pane_id}')" "$dead" "dead pane gone"

# --- check (no flag) is the read-only report; exit 0 clean / 1 orphans ------
cmd_check >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "check (no flag) exits 0 when clean"

# --- completion + keymap: 'check' offered; X binds tum check --cleanup -----
# shellcheck disable=SC1091
source "$HERE/../scripts/tum-completion.bash"
COMP_WORDS=(tum che); COMP_CWORD=1; COMPREPLY=(); _tum_complete
assert_contains "${COMPREPLY[*]}" "check" "completion offers check (not cleanup)"
_tm source-file "$HERE/../scripts/tum-bindings.conf" 2>/dev/null
assert_contains "$(_tm list-keys -T tum-root X 2>/dev/null)" "tum check --cleanup" "keymap binds tum-root X -> tum check --cleanup"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$S2" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
