#!/usr/bin/env bash
# t/steps/63-merges.sh — Step 17 (0.9.0): command merges.
# 0.10.0 (issue 6): `tum borrow --new` creates a POOL instance (home empty); owned is
# opt-in via `--owned` (on `tum borrow` or `tum borrow --new`). tum cleanup --orphans
# and tum close --orphans coexist. tum status (glyph emitter) remains.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "63 — command merges (new=pool, --owned=owned, status/cleanup coexist)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
S="s63$$"
_tm new-session -d -s "$S" -x 140 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- A. `tum borrow --owned` creates an owned instance (home=host) ---
p1="$(cmd_borrow --owned top)"
assert_match "$p1" '^%[0-9]+$' "A: borrow --owned creates a pane"
assert_eq "$host" "$(tum_state_get "$p1" home)" "A: owned (home=host)"

# --- B. `tum borrow --new` creates a POOL instance (home empty); `tum borrow --run --owned` is owned ---
p2="$(cmd_borrow --run top)"
assert_match "$p2" '^%[0-9]+$' "B: tum borrow --run creates a pane"
assert_eq "" "$(tum_state_get "$p2" home)" "B: tum borrow --run is pool (home empty)"
p2b="$(cmd_borrow --owned --run top)"
assert_match "$p2b" '^%[0-9]+$' "B: tum borrow --owned --run creates a pane"
assert_eq "$host" "$(tum_state_get "$p2b" home)" "B: tum borrow --owned --run is owned (home=host)"

# --- C. plain `tum borrow` (no --new) is a pool instance (home empty) ---
p3="$(cmd_borrow logs)"
assert_match "$p3" '^%[0-9]+$' "C: plain borrow creates a pane"
assert_eq "" "$(tum_state_get "$p3" home)" "C: plain borrow is a pool pane (home empty)"

# --- D. tum close --orphans reaps orphans (MERGE-1: 'tum cleanup' is gone) ---
# create an orphan (host dead)
por="$(cmd_borrow --owned top)"; tum_state_set "$por" host "%999999"
out="$(tum close --orphans 2>&1)"
assert_contains "$out" "orphan" "D: tum close --orphans works"

# --- E. tum status runs (glyph emitter) ---
# tum status emits a glyph for the focused pane (status-bar emitter)
export TUM_TARGET_PANE="$host"
out_st="$(cmd_status 2>/dev/null)"
# host with a shown utility emits nothing (visible beside); just verify it runs
assert_eq 0 "$?" "E: tum status runs (glyph emitter)"

# --- F. `tum borrow --help` still shows the new help ---
out_h="$(cmd_borrow --help 2>/dev/null)"
assert_contains "$out_h" "SYNOPSIS" "F: tum borrow --help shows synopsis"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
