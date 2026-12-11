#!/usr/bin/env bash
# t/steps/81-adhoc-bg.sh — issue 13: `tum borrow --bg`/`--background` creates an
# ad-hoc pane hidden (parked), and `--name N` names it so `tum flip N` finds it.
#
# Run:  make test-81-adhoc-bg
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "81 — ad-hoc --bg (hidden) + --name (issue 13)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
tum_ensure_hidden
S="s81$$"
_tm new-session -d -s "$S" -x 160 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$host"

# --bg --name tests: created hidden, named 'tests'
p="$(cmd_borrow --bg --name tests -- sleep 1000)"
assert_match "$p" '^%[0-9]+$' "--bg --name returns a pane id"
assert_eq "" "$(tum_state_get "$p" host)" "--bg: pane is hidden (host empty)"
assert_eq "tests" "$(tum_state_get "$p" util)" "--name: utility named 'tests'"
assert_eq "adhoc" "$(tum_state_get "$p" src)" "adhoc src"

# a plain `tum borrow --` (no --bg) is shown beside the host
ps="$(cmd_borrow -- sleep 2000)"
assert_eq "$host" "$(tum_state_get "$ps" host)" "no --bg: pane is shown (host set)"

# tum flip tests brings the named hidden pane in
export TUM_TARGET_PANE="$host"
fp="$(cmd_flip tests 2>/dev/null)"
assert_eq "$p" "$fp" "tum flip tests finds the named hidden ad-hoc pane"
assert_eq "$host" "$(tum_state_get "$p" host)" "the named pane is now shown at the host"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
