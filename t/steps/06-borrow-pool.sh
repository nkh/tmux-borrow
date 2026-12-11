#!/usr/bin/env bash
# t/steps/06-borrow-pool.sh — Step 2.3: reuse a hidden pool instance (any host) + chooser.
# A hidden pool instance (home empty) is available to ANY host: host B borrows the
# instance host A hid (host→B, home stays empty). When several hidden instances
# exist, the chooser (numbered-list fallback until 6.1) picks one.
# Run:  make test-06-borrow-pool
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

plan "06 — borrow (reuse a hidden pool instance + chooser)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s06$$"
_tm new-session -d -s "$S" -x 120 -y 30
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"

# --- part A: a hidden pool instance is available to a different host ----------
export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow simple)"                  # create a pool instance on A
tum_ensure_hidden
_tm_move "$p1" "$(tum_hidden_session):"; tum_state_set "$p1" host ""   # hide
assert_eq "" "$(tum_state_get "$p1" home)" "pool: home empty"

export TUM_TARGET_PANE="$hostB"
p2="$(cmd_borrow simple)"                  # B borrows the hidden pool instance
assert_eq "$p1" "$p2" "B gets the SAME hidden pool instance"
assert_eq "$hostB" "$(tum_state_get "$p2" host)" "host rebound to B"
assert_eq ""        "$(tum_state_get "$p2" home)" "home stays empty (still pool)"
assert_eq "$(_tm display-message -p -t "$hostB" '#{window_id}')" \
          "$(_tm display-message -p -t "$p2" '#{window_id}')" "B's window now holds it"

# hide it again so part B starts clean
_tm_move "$p2" "$(tum_hidden_session):"; tum_state_set "$p2" host ""

# --- part B: several hidden instances → the chooser --------------------------
# force-create two hidden pool instances (cmd_borrow would reuse; _tum_borrow_create always creates)
export TUM_TARGET_PANE="$hostA"
a1="$(_tum_borrow_create simple "$hostA")"; _tm_move "$a1" "$(tum_hidden_session):"; tum_state_set "$a1" host ""
a2="$(_tum_borrow_create simple "$hostA")"; _tm_move "$a2" "$(tum_hidden_session):"; tum_state_set "$a2" host ""
assert_eq "" "$(tum_state_get "$a1" host)" "a1 hidden"
assert_eq "" "$(tum_state_get "$a2" host)" "a2 hidden"

export TUM_TARGET_PANE="$hostB"
errf="$(mktemp)"
pick="$(printf '1\n' | cmd_borrow simple 2>"$errf")"     # chooser fallback reads "1"
assert_contains "$(cat "$errf")" "$a1" "chooser listed instance a1"
assert_contains "$(cat "$errf")" "$a2" "chooser listed instance a2"
if [[ "$pick" == "$a1" || "$pick" == "$a2" ]]; then ok "chooser picked a listed instance"
else fail "chooser picked [$pick], not a1/a2"; fi
assert_eq "$hostB" "$(tum_state_get "$pick" host)" "picked instance rebound to B"
assert_eq ""        "$(tum_state_get "$pick" home)" "picked instance still pool"

# hide pick again so hostB has no bound instance and two are hidden (chooser reached)
_tm_move "$pick" "$(tum_hidden_session):"; tum_state_set "$pick" host ""

# cancel (invalid choice) → no state change, borrow fails non-zero
rc=0; printf 'x\n' | cmd_borrow simple >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "cancel exits non-zero"; else fail "cancel should exit non-zero"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG" "$errf"
