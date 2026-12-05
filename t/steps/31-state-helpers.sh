#!/usr/bin/env bash
# t/steps/31-state-helpers.sh — Step A1: pure state-string helpers.
#
# tum_state_managed / tum_state_field parse a state string without touching
# tmux; tum_state_has_prefix / tum_state_get delegate to them. This is the
# centralization that keeps the backing store (the pane-scope @tum-state
# option) behind the per-pane accessors alone. Tested with synthetic strings
# so no tmux server is needed.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan() { printf '\n== %s ==\n' "$1"; }
plan "31 — state-string helpers (A1)"

s='tum:util=simple;host=%5;home=;slot=1;geometry=80x20;src=defined;layout=;push='

# managed / not managed
if tum_state_managed "$s"; then ok "managed: tum: prefix detected"; else fail "managed: should be true"; fi
if ! tum_state_managed "bash"; then ok "managed: non-tum string rejected"; else fail "managed: plain string should be false"; fi
if ! tum_state_managed "";    then ok "managed: empty string rejected"; else fail "managed: empty should be false"; fi

# field extraction — every field, including empty ones (home/lay/push empty)
assert_eq "simple"  "$(tum_state_field "$s" util)" "field util"
assert_eq "%5"      "$(tum_state_field "$s" host)" "field host"
assert_eq ""        "$(tum_state_field "$s" home)" "field home (empty)"
assert_eq "1"       "$(tum_state_field "$s" slot)" "field slot"
assert_eq "80x20"   "$(tum_state_field "$s" geometry)" "field geom"
assert_eq "defined" "$(tum_state_field "$s" src)"  "field src"
assert_eq ""        "$(tum_state_field "$s" layout)"  "field lay (empty)"
assert_eq ""        "$(tum_state_field "$s" push)" "field push (empty)"

# a field not present in an abbreviated string -> return 1, no output
tum_state_field 'tum:util=x' nope; rc=$?
assert_eq 1 "$rc" "field absent -> return 1"

# a non-tum string -> return 1
tum_state_field 'bash' util; rc=$?
assert_eq 1 "$rc" "field on a non-tum string -> return 1"

# a value containing '=' is preserved intact (split on the FIRST '=' only)
assert_eq "a=b=c" "$(tum_state_field 'tum:cmd=a=b=c;host=%1' cmd)" "value with '=' preserved"
