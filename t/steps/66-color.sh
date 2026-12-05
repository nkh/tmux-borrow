#!/usr/bin/env bash
# t/steps/66-color.sh — Step 20 (0.9.0): --color and NO_COLOR.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "66 — --color and NO_COLOR"

# --- A. _tum_use_color: --color forces on (overrides NO_COLOR) ---
_tum_reset_globals; unset NO_COLOR
_TUM_OPT_COLOR=always NO_COLOR=1 _tum_use_color && ok "A: --color overrides NO_COLOR (on)" || fail "A: --color should override NO_COLOR"

# --- B. NO_COLOR disables (when no --color) ---
_tum_reset_globals; unset NO_COLOR
_TUM_OPT_COLOR=auto NO_COLOR=1 _tum_use_color && fail "B: NO_COLOR should disable" || ok "B: NO_COLOR disables color"

# --- C. no --color, no NO_COLOR, not a tty -> off (the test runs non-interactive) ---
_tum_reset_globals; unset NO_COLOR
_TUM_OPT_COLOR=auto _tum_use_color && fail "C: should be off without --color on a non-tty" || ok "C: off without --color on a non-tty"

# --- D. --color alone -> on ---
_tum_reset_globals; unset NO_COLOR
_TUM_OPT_COLOR=always _tum_use_color && ok "D: --color alone is on" || fail "D: --color alone should be on"

# --- E. tum ls --color emits ANSI escape codes for the state word ---
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
S="s66$$"
_tm new-session -d -s "$S" -x 140 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
cmd_borrow top >/dev/null
out="$(_TUM_OPT_COLOR=always cmd_ls 2>/dev/null)"
# the 'shown' state should carry a green ANSI code (ESC [ 32 m)
if printf '%s' "$out" | grep -q $'\033\[32m'; then ok "E: --color emits green ANSI for shown state"; else fail "E: no green ANSI code found"; fi

# --- F. NO_COLOR suppresses the ANSI codes (even with the table) ---
out2="$(NO_COLOR=1 _TUM_OPT_COLOR=auto cmd_ls 2>/dev/null)"
if printf '%s' "$out2" | grep -q $'\033'; then fail "F: NO_COLOR leaked ANSI codes"; else ok "F: NO_COLOR suppresses ANSI codes"; fi

# --- G. _tum_color returns plain text when color is off ---
_tum_reset_globals; unset NO_COLOR
plain="$(_TUM_OPT_COLOR=auto _tum_color "$_tum_c_green" hello)"
assert_eq "hello" "$plain" "G: _tum_color plain when off"
colored="$(_TUM_OPT_COLOR=always _tum_color "$_tum_c_green" hello)"
assert_contains "$colored" $'\033[32m' "G: _tum_color wraps when on"
assert_contains "$colored" "hello" "G: colored text keeps the content"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
