#!/usr/bin/env bash
# t/steps/56-complete.sh — Step 10 (0.9.0): tum complete (idempotent ensure-visible).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "56 — tum complete (idempotent ensure-visible)"

S="s56$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
_tm new-session -d -s "$S" -x 140 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- A. complete creates a missing utility (idempotent: re-run is a no-op) ---
p1="$(tum complete top 2>/dev/null | head -1)"
assert_match "$p1" '^%[0-9]+$' "A: complete top creates the pane"
assert_eq "$host" "$(tum_state_get "$p1" host)" "A: pane is shown"
out2="$(tum complete top 2>/dev/null | head -1)"
assert_eq "$p1" "$out2" "A: re-run complete is a no-op (same pane, still shown)"

# --- B. complete shows a hidden pane (idempotent ensure-visible) ---
tum flip top >/dev/null 2>&1   # hide it
assert_eq "" "$(tum_state_get "$p1" host)" "B: pane hidden first"
tum complete top >/dev/null 2>&1
assert_eq "$host" "$(tum_state_get "$p1" host)" "B: complete showed the hidden pane"

# --- C. --session is accepted (FEAT-3/#3): complete ensures the named lot ---
cout="$(tum complete --session foo top 2>&1)"; crc=$?
assert_not_contains "$cout" "not supported" "C: complete --session accepted (no not-supported error)"
_tm has-session -t foo 2>/dev/null && ok "C: complete --session ensured lot 'foo'" || fail "C: lot 'foo' not ensured"
_tm kill-session -t foo 2>/dev/null || true

# --- D. complete is registered in the trie ---
_tum_cmd_resolve complete >/dev/null 2>&1; rc=$?
[[ $rc -eq 0 || $rc -eq 2 ]] 2>/dev/null
out="$(_tum_cmd_resolve complete)"
assert_eq "OK complete" "$out" "D: complete resolves in the trie"

# --- E. complete prefix (comp) works via the trie ---
assert_eq "OK complete" "$(_tum_cmd_resolve comp)" "E: prefix 'comp' -> complete"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
