#!/usr/bin/env bash
# t/steps/33-state-option.sh — Step A3: state is read/written via @tum-state only.
#
# tum_state_has_prefix / tum_state_get read the pane's @tum-state option and
# nothing else — the pane title is never consulted. So a managed pane survives
# any title rename or curses-app title clobber (detection and field reads keep
# working via the option), and a "legacy" pane whose state was only ever in the
# title (no @tum-state option) is NOT recognized: there is no title fallback.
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
plan() { printf '\n== %s ==\n' "$1"; }
plan "33 — read accessors use @tum-state only (no title fallback)"

S="s33$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
pane="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
tum_state_init "$pane" "simple" "$host" "" "1" "" "defined" "" ""

# rename the title (clobber); detection + reads survive via @tum-state
_tm select-pane -t "$pane" -T "renamed-by-hand"
if tum_state_has_prefix "$pane"; then ok "rename: still detected (via @tum-state)"; else fail "rename: lost detection"; fi
assert_eq "simple" "$(tum_state_get "$pane" util)" "rename: util read from @tum-state"
assert_eq "$host"  "$(tum_state_get "$pane" host)" "rename: host read from @tum-state"
assert_eq "1"      "$(tum_state_get "$pane" slot)" "rename: slot read from @tum-state"

# legacy pane: state string only in the title, @tum-state unset -> NOT detected
# (the title is no longer a store; there is no fallback)
legacy="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
_tm select-pane -t "$legacy" -T "tum:util=legacy;host=;home=;slot=2;geom=;src=defined;lay=;push="
_tm set-option -pu -t "$legacy" @tum-state 2>/dev/null   # ensure no option
if ! tum_state_has_prefix "$legacy"; then ok "legacy: not detected (no @tum-state; title is not a store)"; else fail "legacy: should NOT be detected (no title fallback)"; fi
tum_state_get "$legacy" util; rc=$?
assert_eq 1 "$rc" "legacy: tum_state_get returns 1 (no @tum-state)"

# a plain unmanaged pane -> not detected
plain="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
if ! tum_state_has_prefix "$plain"; then ok "plain pane: not managed"; else fail "plain pane: should not be managed"; fi
tum_state_get "$plain" util; rc=$?
assert_eq 1 "$rc" "plain pane: tum_state_get returns 1"

# a stale title is irrelevant: @tum-state is the sole source of truth
_tm select-pane -t "$pane" -T "tum:util=STALE;host=;home=;slot=;geom=;src=defined;lay=;push="
assert_eq "simple" "$(tum_state_get "$pane" util)" "stale title ignored (@tum-state is authoritative)"

_tm kill-session -t "$S" 2>/dev/null || true
