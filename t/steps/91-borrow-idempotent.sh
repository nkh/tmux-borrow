#!/usr/bin/env bash
# t/steps/91-borrow-idempotent.sh — 0.10.0: `tum borrow <layout>` is idempotent.
#
# The reported bug: "running another tum borrow dev.layout created two new
# utilities instead of reusing the hidden/shown ones." This step borrows a
# layout repeatedly and asserts the member pane count stays at 1 (reuse, not
# duplication), including after a hide (the reused-hidden path).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "91 — borrow-layout idempotent (0.10.0)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 300\nslot: 1\n' > "$XDG/tum/alpha.util"
printf 'layout_id: L\nalpha: anchor=host, side=right, size=50%%\n' > "$XDG/tum/L.layout"
S="s91$$"
_tm new-session -d -s "$S" -x 120 -y 30
h="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$h"

count_alpha() { _tm list-panes -a -F '#{pane_id}:#{@tum-util}' | awk -F: -v u=alpha '$2==u' | wc -l | tr -d ' '; }
alpha_pane()  { _tm list-panes -a -F '#{pane_id}:#{@tum-util}' | awk -F: -v u=alpha '$2==u{print $1}' | head -1; }

# --- A. first borrow creates exactly one alpha --------------------------------
cmd_borrow L >/dev/null 2>&1
assert_eq "1" "$(count_alpha)" "A: first borrow creates one alpha"

# --- B. second borrow reuses (no duplicate) — the bug was a second alpha ------
cmd_borrow L >/dev/null 2>&1
assert_eq "1" "$(count_alpha)" "B: second borrow reuses (no duplicate alpha)"

# --- C. third borrow still idempotent -----------------------------------------
cmd_borrow L >/dev/null 2>&1
assert_eq "1" "$(count_alpha)" "C: third borrow still idempotent"

# --- D. re-borrow is silent (no "reusing hidden instance" noise) -------------
err="$(cmd_borrow L 2>&1 >/dev/null)"
assert_eq "" "$err" "D: re-borrow is silent (no reuse notice unless --verbose)"

# --- E. hide alpha, then re-borrow brings it back (reuses hidden), no dup ----
ap="$(alpha_pane)"
_tum_flip_hide "$ap" 2>/dev/null || true
assert_eq "" "$(tum_state_get "$ap" host 2>/dev/null)" "E1: alpha hidden before re-borrow"
cmd_borrow L >/dev/null 2>&1
assert_eq "1" "$(count_alpha)" "E2: re-borrow after hide brings alpha back (no dup)"
assert_eq "$h" "$(tum_state_get "$(alpha_pane)" host 2>/dev/null)" "E3: reused alpha is shown at the host"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
