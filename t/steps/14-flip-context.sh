#!/usr/bin/env bash
# t/steps/14-flip-context.sh — Step 3.2: tum flip (context-aware via tum_target).
# With no slot, tum_target resolves: focused borrowed pane → host's single
# borrowed thing → chooser when the host has several → nothing. flip then hides
# the resolved pane.
# Run:  make test-14-flip-context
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

plan "14 — tum flip (context-aware via tum_target)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\nslot: 2\n' > "$XDG/tum/logs.util"
tum_ensure_hidden

S="s14$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"

# --- scenario 1: focused on a borrowed pane -> flip hides just it ------------
export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow simple)"
export TUM_TARGET_PANE="$p1"              # focus is on the borrowed pane itself
f="$(cmd_flip)"
assert_eq "$p1" "$f" "focused borrowed pane: flip targets just it"
assert_eq "" "$(tum_state_get "$p1" host)" "focused borrowed pane: hidden (host cleared)"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p1" '#{session_name}')" "focused borrowed pane: in hidden session"

# --- scenario 2: from a host with one borrowed thing -> flip hides that ------
export TUM_TARGET_PANE="$hostA"
cmd_flip 1 >/dev/null                     # bring p1 back
assert_eq "$hostA" "$(tum_state_get "$p1" host)" "p1 shown again"
f="$(cmd_flip)"                           # no slot; host has exactly one shown
assert_eq "$p1" "$f" "host with one thing: flip targets it"
assert_eq "" "$(tum_state_get "$p1" host)" "host with one thing: hidden"

# --- scenario 3: host with several -> chooser --------------------------------
export TUM_TARGET_PANE="$hostA"
cmd_flip 1 >/dev/null                     # show p1
p2="$(cmd_borrow logs)"                   # second shown borrowed thing on host A
assert_eq "$hostA" "$(tum_state_get "$p2" host)" "p2 shown on host A"
errf="$(mktemp)"
f="$(printf '1\n' | cmd_flip 2>"$errf")"   # chooser over the two shown panes
assert_contains "$(cat "$errf")" "$p1" "chooser listed p1"
assert_contains "$(cat "$errf")" "$p2" "chooser listed p2"
if [[ "$f" == "$p1" || "$f" == "$p2" ]]; then ok "chooser picked a listed pane"; else fail "chooser picked [$f], not p1/p2"; fi
assert_eq "" "$(tum_state_get "$f" host)" "chooser pick: hidden"
# the other one is still shown
other="$p1"; [[ "$f" == "$p1" ]] && other="$p2"
assert_eq "$hostA" "$(tum_state_get "$other" host)" "the non-picked pane stays shown"

# nothing to flip -> exits non-zero
export TUM_TARGET_PANE="$hostA"
_tm_kill "$p1" 2>/dev/null; _tm_kill "$p2" 2>/dev/null
# clear any leftover shown on host A (kill the panes above already did); flip finds nothing
rc=0; cmd_flip >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "nothing to flip exits non-zero"; else fail "nothing-to-flip should exit non-zero"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG" "$errf"