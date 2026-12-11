#!/usr/bin/env bash
# t/steps/30-edge.sh — Step 7.2: edge cases (harden, no new features).
# - Move a borrowed pane across sessions: state (the tum: title) travels with it.
# - Push across sessions: push from one, pop in another.
# - Kill a host: tum check reports the orphan.
# - Kill a utility: it is gone with no dangling state.
# - kill-server + restart: no leftover state (state lives in pane titles, not an
#   external store); a fresh borrow works on the restarted server.
# Run:  make test-30-edge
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

plan "30 — edge cases"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\n' > "$XDG/tum/logs.util"
tum_ensure_hidden

# --- A: move a borrowed pane across sessions -> state travels -----------------
S="s30a$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow --owned --run simple)"                    # owned (home=A)
assert_eq "$hostA" "$(tum_state_get "$p1" home)" "owned utility home=A before move"
# a second session with its own host pane
S2="s30b$$"
_tm new-session -d -s "$S2" -x 200 -y 50
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S2" -n a)"
# move the utility pane into session B (beside hostB)
_tm join-pane -h -s "$p1" -t "$hostB" -d
assert_eq "simple" "$(tum_state_get "$p1" util)" "after cross-session move: util still readable (state traveled)"
assert_eq "$hostA" "$(tum_state_get "$p1" home)" "after cross-session move: home field traveled"
assert_eq "$S2" "$(_tm display-message -p -t "$p1" '#{session_name}')" "the pane now lives in session B"

# --- B: push across sessions ------------------------------------------------
export TUM_TARGET_PANE="$hostA"
p2="$(cmd_borrow logs)"                    # pool utility on hostA
export TUM_TARGET_PANE="$p2"
cmd_push >/dev/null                        # push logs onto the stack (host cleared)
assert_eq "" "$(tum_state_get "$p2" host)" "push: host cleared"
# pop from session B (hostB)
export TUM_TARGET_PANE="$hostB"
popped="$(cmd_pop)"
assert_eq "$p2" "$popped" "pop in session B reattaches the pushed pane"
assert_eq "$hostB" "$(tum_state_get "$p2" host)" "popped pane bound to hostB (cross-session)"

# --- C: kill a host -> tum check reports the orphan -------------------------
S3="s30c$$"
_tm new-session -d -s "$S3" -x 200 -y 50
hostC="$(_tm new-window -P -F '#{pane_id}' -t "$S3" -n a)"
export TUM_TARGET_PANE="$hostC"
p3="$(cmd_borrow simple)"
_tm_kill "$hostC"                          # kill the host -> p3 is an orphan
out="$(cmd_check)"; rc=$?
assert_contains "$out" "simple" "kill host: check lists the orphan utility"
assert_contains "$out" "gone"  "kill host: check says the host is gone"
if [[ "$rc" -ne 0 ]]; then ok "kill host: check returns non-zero (orphan found)"; else fail "check should return non-zero for an orphan"; fi

# --- D: kill a utility -> gone, no dangling state ---------------------------
S4="s30d$$"
_tm new-session -d -s "$S4" -x 200 -y 50
hostD="$(_tm new-window -P -F '#{pane_id}' -t "$S4" -n a)"
export TUM_TARGET_PANE="$hostD"
p4="$(cmd_borrow simple)"
_tm_kill "$p4"                             # kill the utility pane itself
allpanes="$(_tm list-panes -a -F '#{pane_id}')"
assert_not_contains "$allpanes" "$p4" "kill utility: pane gone from list-panes -a"
out2="$(cmd_check)"; rc2=$?
assert_not_contains "$out2" "$p4" "kill utility: no dangling orphan entry (state died with the pane)"
if [[ "$rc2" -eq 0 ]]; then ok "kill utility: check clean (no orphan)"; else fail "kill utility should leave no orphan"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$S2" 2>/dev/null || true
_tm kill-session -t "$S3" 2>/dev/null || true
_tm kill-session -t "$S4" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true

# --- E: kill-server + restart -> no leftover state; fresh borrow works -------
# Uses a DEDICATED socket so the shared test server is untouched.
EDGE_SOCK="tum-edge-$$"
export TUM_SOCKET="$EDGE_SOCK" TUM_TEST_SOCKET="$EDGE_SOCK"
tum_server_start
ES="s30e$$"
_tm new-session -d -s "$ES" -x 200 -y 50
ehost="$(_tm new-window -P -F '#{pane_id}' -t "$ES" -n a)"
export TUM_TARGET_PANE="$ehost"
cmd_borrow simple >/dev/null
managed() { _tm list-panes -a -F '#{?#{@tum-util},tum:managed,}' | grep -c '^tum:managed' || true; }
before="$(managed)"
if [[ "$before" -ge 1 ]]; then ok "edge server: state present before kill-server ($before managed pane(s))"; else fail "edge server should have state before kill"; fi
# kill the server entirely; state is in @tum-state pane options (no external store), so nothing dangles
"$TUM_BIN" -L "$EDGE_SOCK" kill-server 2>/dev/null || true
tum_server_start                          # restart on the same socket
after="$(managed 2>/dev/null || true)"
assert_eq "0" "$after" "after kill-server + restart: no leftover state (state died with the panes)"
# a fresh borrow works on the restarted server
ES2="s30e2$$"
_tm new-session -d -s "$ES2" -x 200 -y 50
ehost2="$(_tm new-window -P -F '#{pane_id}' -t "$ES2" -n a)"
export TUM_TARGET_PANE="$ehost2"
p5="$(cmd_borrow simple)"
tum_state_has_prefix "$p5"
if [[ $? -eq 0 ]]; then ok "after restart: a fresh borrow works (state stored in the new pane title)"; else fail "fresh borrow should work after restart"; fi

"$TUM_BIN" -L "$EDGE_SOCK" kill-server 2>/dev/null || true
rm -rf "$XDG"