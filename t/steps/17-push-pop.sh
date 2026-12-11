#!/usr/bin/env bash
# t/steps/17-push-pop.sh — Step 4.1: tum push / tum pop (LIFO stack, N4).
# push detaches the tum_target pane onto a stack: geom captured, push=<seq>,
# host cleared (home untouched); the pane is not reachable by tum flip or
# borrow while pushed. pop attaches the highest-push pane to the current host at
# its recorded geom, consuming it. Two pushes pop in LIFO order.
# Run:  make test-17-push-pop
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

plan "17 — tum push / tum pop (LIFO stack)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\nslot: 2\n' > "$XDG/tum/logs.util"
tum_ensure_hidden

S="s17$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"

# push simple from host A
export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow simple)"
_tm resize-pane -t "$p1" -x 40 -y 20
resized="$(_tm display-message -p -t "$p1" '#{pane_width}x#{pane_height}')"
export TUM_TARGET_PANE="$p1"               # focus on the thing to push
pu="$(cmd_push)"
assert_eq "$p1" "$pu" "push returns the pushed pane"
assert_eq "" "$(tum_state_get "$p1" host)" "push: host cleared"
assert_eq "1" "$(tum_state_get "$p1" push)" "push: push=1"
assert_eq "$resized" "$(tum_state_get "$p1" geometry)" "push: geom captured"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p1" '#{session_name}')" "push: in hidden session"

# from host B, pop attaches it at the recorded geom
export TUM_TARGET_PANE="$hostB"
po="$(cmd_pop)"
assert_eq "$p1" "$po" "pop returns the pushed pane"
assert_eq "$hostB" "$(tum_state_get "$p1" host)" "pop: bound to host B"
assert_eq "" "$(tum_state_get "$p1" push)" "pop: consumed (push cleared)"
assert_eq "$resized" "$(_tm display-message -p -t "$p1" '#{pane_width}x#{pane_height}')" "pop: geom restored"

# while pushed, tum flip does not find it
export TUM_TARGET_PANE="$p1"
cmd_push >/dev/null                        # push it again
export TUM_TARGET_PANE="$hostB"
rc=0; cmd_flip 1 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "flip does not find a pushed pane"; else fail "flip should not find a pushed pane"; fi
# and borrow does not reuse the pushed pane (creates a fresh one)
export TUM_TARGET_PANE="$hostB"
p1b="$(cmd_borrow simple)"
if [[ "$p1b" != "$p1" ]]; then ok "borrow does not reuse a pushed pane (created fresh)"; else fail "borrow reused the pushed pane"; fi
# clean up that extra pane so the LIFO check is clean
_tm_kill "$p1b" 2>/dev/null

# push two, pop twice -> LIFO order
export TUM_TARGET_PANE="$hostB"
cmd_pop >/dev/null 2>/dev/null              # pop p1 back off the stack first (it's still pushed)
# borrow two fresh utilities and push both
ps1="$(cmd_borrow simple)"; export TUM_TARGET_PANE="$ps1"; cmd_push >/dev/null   # stack: [ps1]
export TUM_TARGET_PANE="$hostB"
ps2="$(cmd_borrow logs)";  export TUM_TARGET_PANE="$ps2"; cmd_push >/dev/null   # stack: [ps1, ps2] (ps2 higher)
export TUM_TARGET_PANE="$hostB"
o1="$(cmd_pop)"; assert_eq "$ps2" "$o1" "LIFO: first pop is the highest (ps2)"
o2="$(cmd_pop)"; assert_eq "$ps1" "$o2" "LIFO: second pop is the next (ps1)"

# empty stack -> non-zero
rc=0; cmd_pop >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "empty stack: pop exits non-zero"; else fail "empty stack pop should exit non-zero"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"