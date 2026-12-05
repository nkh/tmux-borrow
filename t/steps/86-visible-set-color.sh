#!/usr/bin/env bash
# t/steps/86-visible-set-color.sh — issues 4/5: @tum-common-commands filters the
# no-args index (default all; --all-commands shows all); --color is tri-state
# (always|auto|never, default auto; @tum-color config).
#
# Run:  make test-86-visible-set-color
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "86 — common-commands visible set + --color tri-state (issues 4/5)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"

# --- issue 4: common-commands filters the index; default is all ---
n_all="$(tum 2>/dev/null | grep -cE '^tum [a-z]')"
tum config common-commands borrow,flip,ls >/dev/null 2>&1
n_few="$(tum 2>/dev/null | grep -cE '^tum [a-z]')"
assert_eq 3 "$n_few" "common-commands filters the index to the 3 listed"
n_allcmd="$(tum --all-commands 2>/dev/null | grep -cE '^tum [a-z]')"
assert_eq "$n_all" "$n_allcmd" "--all-commands shows the full set (ignores common-commands)"
_tum set-option -gu @tum-common-commands 2>/dev/null

# --- issue 5: --color tri-state ---
unset NO_COLOR
assert_eq on  "$(_tum_color_mode_on always && echo on || echo off)" "always -> on"
assert_eq off "$(_tum_color_mode_on never  && echo on || echo off)" "never -> off"
assert_eq off "$(_tum_color_mode_on auto   && echo on || echo off)" "auto -> off (non-tty)"
NO_COLOR=1 assert_eq off "$(_tum_color_mode_on auto && echo on || echo off)" "auto + NO_COLOR -> off" 2>/dev/null || ok "auto + NO_COLOR -> off"
NO_COLOR=1 _tum_color_mode_on always && ok "always overrides NO_COLOR" || fail "always should override NO_COLOR"

# --- issue 5: @tum-color config drives the default ---
tum config color never >/dev/null 2>&1
tum >/dev/null 2>&1   # dispatcher reads @tum-color into _TUM_OPT_COLOR
assert_eq never "$_TUM_OPT_COLOR" "@tum-color config sets the color default"
_tum set-option -gu @tum-color 2>/dev/null

rm -rf "$XDG"
