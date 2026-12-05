#!/usr/bin/env bash
# t/steps/07-new-owned.sh — Step 2.4: tum borrow --run (owned instance) + the stealing table.
# `tum borrow --new` always creates with home=<current> (owned). The stealing table's
# owned rows: a hidden owned instance is re-borrowable only by its home host;
# another host is denied (creates a fresh pool instance instead); a shown owned
# instance bound to its home is likewise not taken by another host.
# Run:  make test-07-new-owned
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

plan "07 — tum borrow --run (owned) + stealing table (owned rows)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s07$$"
_tm new-session -d -s "$S" -x 120 -y 30
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"

# tum borrow --owned --run → owned instance (home = creating host). (Issue 6: bare `tum
# new` is pool; `--owned` opts into owned.)
export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow --owned --run simple)"
assert_eq "$hostA" "$(tum_state_get "$p1" home)" "new: home = creating host (owned)"
assert_eq "$hostA" "$(tum_state_get "$p1" host)" "new: host = creating host"
assert_eq "defined" "$(tum_state_get "$p1" src)" "new: src=defined"

# hide it (flip lands in 3.1): move to hidden session + clear host
_tm_move "$p1" "$(tum_hidden_session):"; tum_state_set "$p1" host ""
assert_eq "$hostA" "$(tum_state_get "$p1" home)" "hidden owned: home preserved"
assert_eq ""       "$(tum_state_get "$p1" host)" "hidden owned: host cleared"

# stealing table — owned, hidden, borrower is a DIFFERENT host → DENIED
# (host B's `tum borrow simple` must NOT take A's owned instance; it creates a pool one)
export TUM_TARGET_PANE="$hostB"
p2="$(cmd_borrow simple)"
if [[ "$p2" != "$p1" ]]; then ok "B denied A's owned instance (created a fresh one)"; else fail "B stole A's owned instance"; fi
assert_eq ""        "$(tum_state_get "$p2" home)" "B's instance is pool (home empty)"
assert_eq "$hostB"  "$(tum_state_get "$p2" host)" "B's instance bound to B"
# A's owned instance is still hidden, untouched
assert_eq ""        "$(tum_state_get "$p1" host)" "A's owned instance still hidden"
assert_eq "$hostA"  "$(tum_state_get "$p1" home)" "A's owned instance still home=A"

# stealing table — owned, hidden, borrower is the HOME host → re-show
# (p2 is still shown on B, so only A's owned p1 is hidden; A re-borrows it directly)
export TUM_TARGET_PANE="$hostA"
p3="$(cmd_borrow simple)"
assert_eq "$p1"     "$p3"                          "A re-borrows its OWN owned instance"
assert_eq "$hostA"  "$(tum_state_get "$p3" host)" "A's owned instance rebound to A"
assert_eq "$hostA"  "$(tum_state_get "$p3" home)" "A's owned instance home unchanged"

# remove B's pool instance so B has no bound instance for the next check
_tm_kill "$p2"

# stealing table — owned, shown bound to home, borrower is a different host → DENIED
# (p3==p1 is shown on A; B borrowing must not take it; creates another pool instance)
export TUM_TARGET_PANE="$hostB"
p4="$(cmd_borrow simple)"
if [[ "$p4" != "$p1" ]]; then ok "B denied A's shown owned instance"; else fail "B stole A's shown owned instance"; fi
assert_eq ""        "$(tum_state_get "$p4" home)" "B's second instance is pool"
assert_eq "$hostB"  "$(tum_state_get "$p4" host)" "B's second instance bound to B"
assert_eq "$hostA"  "$(tum_state_get "$p1" host)" "A's owned instance still bound to A (untouched)"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
