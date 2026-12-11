#!/usr/bin/env bash
# t/steps/04-borrow-create.sh — Step 2.1: borrow (create branch).
# From a host pane, `tum borrow simple` attaches a new pane beside it; state is
# util=simple, host=<host>, home= (pool), a non-empty slot (the declared one if
# free), src=defined; the pane is alive running the command.
# Run:  make test-04-borrow-create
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

plan "04 — borrow (create branch)"

# self-contained defs dir: sleep is always present, stays alive, sets no title
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"

S="s04$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$host"          # pin the host for tum_current_pane

pane="$(cmd_borrow simple)"
assert_match "$pane" '^%[0-9]+$' "borrow returns a pane id"
if [[ "$pane" != "$host" ]]; then ok "borrowed pane is a new pane"; else fail "borrowed pane == host"; fi

# beside the host: same window
assert_eq "$(_tm display-message -p -t "$host" '#{window_id}')" \
          "$(_tm display-message -p -t "$pane" '#{window_id}')" \
          "borrowed pane shares the host's window"

# state
assert_eq "simple"  "$(tum_state_get "$pane" util)"  "util=simple"
assert_eq "$host"   "$(tum_state_get "$pane" host)"  "host=<host>"
assert_eq ""        "$(tum_state_get "$pane" home)"  "home empty (pool)"
slot="$(tum_state_get "$pane" slot)"
assert_contains "$slot" "" "slot non-empty"   # always true; the next asserts the value
assert_eq "1" "$slot" "declared slot honored (1 was free)"
assert_eq "defined" "$(tum_state_get "$pane" src)" "src=defined"

# pane alive running sleep (let sh -c exec sleep)
sleep 0.3
assert_contains  "$(_tm list-panes -a -F '#{pane_id}')" "$pane" "borrowed pane alive"
assert_eq "sleep" "$(_tm display-message -p -t "$pane" '#{pane_current_command}')" "running sleep"

# the host pane is unmanaged (only the borrowed pane carries tum:)
tum_state_has_prefix "$host"; if [[ $? -ne 0 ]]; then ok "host pane unmanaged"; else fail "host pane unexpectedly managed"; fi

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
