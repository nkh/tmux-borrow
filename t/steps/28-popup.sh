#!/usr/bin/env bash
# t/steps/28-popup.sh — tum bindings (read-only stdout list; --popup reminder).
# `tum run` (the command launcher) was removed (2026-11-30); `tum popup` was
# removed earlier. `tum bindings` prints every binding to stdout, parsed from
# tum-bindings.conf (the same source as the keymap); --popup wraps it in a
# read-only display-popup. Run:  make test-28-popup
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

plan "28 — tum bindings (read-only stdout list)"

# tum bindings: prints every binding to stdout (parsed from tum-bindings.conf)
out="$(cmd_bindings)"
assert_contains "$out" "tum borrow" "bindings lists the borrow binding"
assert_contains "$out" "tum close"  "bindings lists the close binding"
assert_contains "$out" "tum flip"   "bindings lists the flip bindings"
assert_contains "$out" "tum-flip"   "bindings shows the H -> tum-flip entry"
assert_contains "$out" "tum-root"   "bindings shows the tum-root table"
