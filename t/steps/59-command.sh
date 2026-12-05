#!/usr/bin/env bash
# t/steps/59-command.sh — `tum run` and `tum command` are BOTH GONE.
# COMP-1 originally renamed `command`->`run`; `tum run` was later removed
# (2026-11-30) — there is no command launcher. This step guards against an
# accidental return: both names must resolve to NONE and dispatch as unknown.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "59 — tum run / tum command are gone (no launcher)"

IMPL="${TUM_IMPL:-bash}"

# `run` and `command` are not registered — the trie resolves them to NONE.
assert_eq "NONE" "$(_tum_cmd_resolve run)"     "run is not a registered command"
assert_eq "NONE" "$(_tum_cmd_resolve command)" "command is not a registered command"

# `tum run` / `tum command` dispatch to unknown-command (rc 2), not a launcher.
tum run >/dev/null 2>&1;     assert_eq 2 "$?" "$IMPL: 'tum run' is an unknown command (rc 2)"
tum command >/dev/null 2>&1; assert_eq 2 "$?" "$IMPL: 'tum command' is an unknown command (rc 2)"

# the command-list helper that fed the removed launcher is gone too.
if ! declare -F _tum_command_list >/dev/null 2>&1; then ok "_tum_command_list is gone"; else fail "_tum_command_list should be gone"; fi

exit 0
