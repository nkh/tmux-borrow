#!/usr/bin/env bash
# t/steps/28-popup.sh — tum bindings (live read-only stdout list; --popup
# reminder). The default listing is LIVE (tmux list-keys on this server), so
# the step registers the suggested keymap first (the blessed path); --popup
# wraps either view in a read-only display-popup. Run:  make test-28-popup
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

plan "28 — tum bindings (read-only stdout list, live view)"

# keymap state: register the suggested map so the live view has content
"$HERE/../scripts/tum-register-bindings" --defaults >/dev/null 2>&1

# tum bindings: prints the live description-first listing
out="$(cmd_bindings)"
assert_contains "$out" "tum borrow" "bindings lists the borrow binding"
assert_contains "$out" "tum close"  "bindings lists the close binding"
assert_contains "$out" "tum flip"   "bindings lists the flip bindings"
assert_contains "$out" "After <prefix> H" "bindings shows the H flip-flop entry path"
assert_contains "$out" "tum-root"   "bindings shows the tum-root table"
