#!/usr/bin/env bash
# t/steps/42-break.sh — Step T5: tum break (promote a borrowed pane to a window).
#
# tum break moves the shown borrowed pane into its own window (break-pane) and
# wipes its managed state. The process survives, the pane leaves the host window,
# and it is no longer managed. Nothing to break -> error.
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
plan() { printf '\n== %s ==\n' "$1"; }
plan "42 — tum break (T5)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
S="s42$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple)"                  # shown beside host
sleep 0.2
pid_before="$(_tm display-message -p -t "$pane" '#{pane_pid}')"

# --- T5.1: break promotes the pane to a new window; it is unmanaged -----------
win="$(cmd_break)"
assert_match "$win" '^@[0-9]+$' "T5.1: break returns a new window id"
if ! tum_state_has_prefix "$pane"; then ok "T5.1: pane unmanaged after break"; else fail "T5.1: pane should be unmanaged"; fi
assert_eq "$pid_before" "$(_tm display-message -p -t "$pane" '#{pane_pid}')" "T5.1: same process after break"
host_win="$(_tm display-message -p -t "$host" '#{window_id}')"
pane_win="$(_tm display-message -p -t "$pane" '#{window_id}')"
if [[ "$pane_win" != "$host_win" ]]; then ok "T5.1: pane now in its own window"; else fail "T5.1: pane should be in a new window"; fi
hostpanes="$(_tm list-panes -t "$host_win" -F '#{pane_id}')"
assert_not_contains "$hostpanes" "$pane" "T5.1: pane gone from the host window"
assert_not_contains "$(cmd_ls)" "simple" "T5.1: broken pane not in tum ls"

# nothing to break -> error
rc=0; cmd_break >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "T5.1: nothing to break -> error"

# --- T5.2: break keymap + completion -----------------------------------------
# shellcheck disable=SC1091
source "$HERE/../scripts/tum-completion.bash"
COMP_WORDS=(tum br); COMP_CWORD=1; _tum_complete
assert_contains "${COMPREPLY[*]}" "break" "T5.2: completion offers break"
_tm source-file "$HERE/../scripts/tum-bindings.conf" 2>/dev/null
assert_contains "$(_tm list-keys -T tum-root k 2>/dev/null)" "tum break" "T5.2: keymap binds tum-root k -> tum break"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
