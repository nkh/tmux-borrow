#!/usr/bin/env bash
# t/steps/05-borrow-reuse-host.sh — Step 2.2: reuse a hidden instance bound to this host.
# Resolution step 1 (already host-bound → no-op) and step 2 (a hidden instance →
# bring the SAME pane back, process not restarted). Hiding is done by hand here
# (flip lands in 3.1): move-pane to the hidden session + clear host.
# Run:  make test-05-borrow-reuse-host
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

plan "05 — borrow (reuse a hidden instance bound to this host)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"

S="s05$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$host"

# create
p1="$(cmd_borrow simple)"
sleep 0.3
assert_eq "sleep" "$(_tm display-message -p -t "$p1" '#{pane_current_command}')" "created running sleep"

# step 1: re-borrow while still shown → the same pane (no-op, already host-bound)
p1b="$(cmd_borrow simple)"
assert_eq "$p1" "$p1b" "re-borrow while shown is a no-op (same pane)"

# hide by hand (flip lands in 3.1): move to hidden session + clear host
tum_ensure_hidden
_tm_move "$p1" "$(tum_hidden_session):"
tum_state_set "$p1" host ""
assert_eq ""        "$(tum_state_get "$p1" host)" "hidden: host cleared"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p1" '#{session_name}')" "hidden: in the hidden session"
assert_not_contains "$(_tm list-panes -t "$(_tm display-message -p -t "$host" '#{window_id}')" -F '#{pane_id}')" "$p1" "hidden: gone from the host's window"

# step 2: re-borrow from the same host → brings the SAME pane back (not restarted)
p2="$(cmd_borrow simple)"
assert_eq "$p1" "$p2" "re-borrow brings the SAME pane id back"
assert_eq "$host" "$(tum_state_get "$p2" host)" "host re-bound to the same host"
assert_eq "$(_tm display-message -p -t "$host" '#{window_id}')" \
          "$(_tm display-message -p -t "$p2" '#{window_id}')" "back in the host's window"
assert_eq "sleep" "$(_tm display-message -p -t "$p2" '#{pane_current_command}')" "still running sleep (process moved, not restarted)"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
