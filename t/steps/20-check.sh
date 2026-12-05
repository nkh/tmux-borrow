#!/usr/bin/env bash
# t/steps/20-check.sh — Step 4.4: tum check (orphans).
# tum check lists panes whose host points at a dead pane id, marked `!`, and
# returns non-zero when orphans exist. Re-borrowing an orphan from a live host
# clears the dead binding (an orphan counts as hidden for resolution).
# Run:  make test-20-check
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

plan "20 — tum check (orphans)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s20$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"

export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow simple)"
assert_eq "$hostA" "$(tum_state_get "$p1" host)" "borrowed from host A"

# kill host A -> p1's host binding is now dead (orphan)
_tm_kill "$hostA"
out="$(cmd_check)"; rc=$?
assert_contains "$out" "simple" "check lists the orphan utility"
assert_contains "$out" "gone"  "check says the host is gone"
if [[ "$rc" -ne 0 ]]; then ok "check returns non-zero when orphans exist"; else fail "check should return non-zero for orphans"; fi

# re-borrow from host B reclaims the orphan (clears the dead binding)
export TUM_TARGET_PANE="$hostB"
p2="$(cmd_borrow simple)"
assert_eq "$p1" "$p2" "re-borrow reclaims the orphan pane (same pane id)"
assert_eq "$hostB" "$(tum_state_get "$p2" host)" "host re-bound to B (dead binding cleared)"

# check is now clean
out2="$(cmd_check)"; rc2=$?
assert_not_contains "$out2" "simple" "check clean after the orphan was reclaimed"
if [[ "$rc2" -eq 0 ]]; then ok "check returns 0 when clean"; else fail "check should return 0 when clean"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"