#!/usr/bin/env bash
# t/steps/68-config.sh — Step 22 (0.9.0) + issue 19: tum config schema view +
# get/set + config-file persistence (--load/--init).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "68 — tum config (schema / get / set / file)"

# isolate the config file (issue 19: set writes to $XDG_CONFIG_HOME/tum/config)
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"

# --- A. config is registered in the trie ---
assert_eq "OK config" "$(_tum_cmd_resolve config)" "A: config resolves in the trie"

# --- B. set a value, then get it back (live @tum-* + persisted to the file) ---
out="$(tum config popup-size 90x80 2>&1)"
assert_contains "$out" "@tum-popup-size=90x80" "B: set reports the assignment"
assert_eq "90x80" "$(tum config popup-size 2>/dev/null)" "B: get returns the set value"
assert_contains "$(cat "$XDG/tum/config")" "popup-size=90x80" "B: set persisted to the config file"

# --- C. the value persists across a second invocation ---
assert_eq "90x80" "$(tum config popup-size 2>/dev/null)" "C: value persists across invocations"

# --- D. `tum config` (no arg) prints the schema: KEY/VALUE/DEFAULT/STATUS ---
list="$(tum config 2>/dev/null)"
assert_contains "$list" "KEY" "D: schema prints the header"
assert_contains "$list" "popup-size" "D: schema lists popup-size"
assert_contains "$list" "90x80" "D: schema shows the set value (90x80)"
assert_not_contains "$list" "no-op" "D: schema has no no-op keys (all honored)"
# the autoload stamp @tum-config-loaded is an internal marker (a timestamp), not
# user config — it must NOT appear in the custom tail (it overflowed the columns
# and confused readers). Set it explicitly, then assert it is hidden.
_tm set-option -g @tum-config-loaded 1795470709 2>/dev/null
assert_not_contains "$(tum config 2>/dev/null)" "config-loaded" "D: internal @tum-config-loaded marker hidden from config show"

# --- E. set another known key (default-position, now honored) ---
tum config default-position left >/dev/null 2>&1
assert_eq "left" "$(tum config default-position 2>/dev/null)" "E: default-position set+get"

# --- F. get an unset key -> empty, non-zero ---
tum config no-such-key 2>/dev/null; rc=$?
[[ $rc -ne 0 ]] && ok "F: get unset key exits non-zero (rc=$rc)" || fail "F: unset key should exit non-zero"

# --- G. --list / --schema are accepted as the default ---
assert_contains "$(tum config --schema 2>/dev/null)" "popup-size" "G: --schema works (same as bare config)"

# --- H. --load re-reads the file into @tum-* (after a server unset) ---
_tm set-option -gu @tum-popup-size 2>/dev/null
assert_eq "" "$(tum config popup-size 2>/dev/null || true)" "H: unset live before --load"
tum config --load >/dev/null 2>&1
assert_eq "90x80" "$(tum config popup-size 2>/dev/null)" "H: --load restored popup-size from the file"

# cleanup the test options so other steps don't see them
_tm set-option -gu @tum-popup-size 2>/dev/null
_tm set-option -gu @tum-default-position 2>/dev/null
rm -rf "$XDG"
