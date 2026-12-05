#!/usr/bin/env bash
# t/steps/50-attribute-rename.sh — Step 4 (0.9.0): @tum-* per-field state store.
# Verifies the state-source switch: state lives in INDIVIDUAL @tum-* pane options
# (no serialized @tum-state string, no parsing on read), the geom/lay fields are
# renamed to geometry/layout, a new session field exists, and the pane title is
# never the source of truth.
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
plan "50 — @tum-* per-field state (no @tum-state, no title parse)"

S="s50$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
pane="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
tum_state_init "$pane" "simple" "$host" "" "1" "80x24" "defined" "dev:" ""

# --- A. every field is its own @tum-* option ---
assert_eq "simple" "$(_tm show-options -p -v -t "$pane" @tum-util)"     "A: @tum-util set"
assert_eq "$host"  "$(_tm show-options -p -v -t "$pane" @tum-host)"     "A: @tum-host set"
assert_eq "1"      "$(_tm show-options -p -v -t "$pane" @tum-slot)"     "A: @tum-slot set"
assert_eq "80x24"  "$(_tm show-options -p -v -t "$pane" @tum-geometry)" "A: @tum-geometry set (renamed from geom)"
assert_eq "defined" "$(_tm show-options -p -v -t "$pane" @tum-src)"     "A: @tum-src set"
assert_eq "dev:"   "$(_tm show-options -p -v -t "$pane" @tum-layout)"   "A: @tum-layout set (renamed from lay)"

# --- B. there is NO serialized @tum-state option anymore ---
out="$(_tm show-options -p -v -t "$pane" @tum-state 2>/dev/null)"
assert_eq "" "$out" "B: no @tum-state serialized string exists"

# --- C. the new session field exists (empty by default; filled by stash) ---
assert_eq "" "$(_tm show-options -p -v -t "$pane" @tum-session)" "C: @tum-session present, empty by default"
assert_eq "" "$(_tm show-options -p -v -t "$pane" @tum-push)"     "C: @tum-push present, empty"

# --- D. tum_state_get reads @tum-* directly (no string round-trip) ---
assert_eq "simple" "$(tum_state_get "$pane" util)"     "D: get util (direct option read)"
assert_eq "80x24"  "$(tum_state_get "$pane" geometry)" "D: get geometry (renamed field)"
assert_eq "dev:"   "$(tum_state_get "$pane" layout)"   "D: get layout (renamed field)"

# --- E. the old field names geom/lay are gone (read returns empty) ---
assert_eq "" "$(tum_state_get "$pane" geom 2>/dev/null)" "E: geom field name is gone"
assert_eq "" "$(tum_state_get "$pane" lay 2>/dev/null)"  "E: lay field name is gone"

# --- F. the pane title is NOT the source of truth ---
_tm select-pane -t "$pane" -T "clobbered-by-app"
assert_eq "simple" "$(tum_state_get "$pane" util)" "F: util read after title clobber (title irrelevant)"
if tum_state_has_prefix "$pane"; then ok "F: still managed after title clobber"; else fail "F: lost detection after clobber"; fi

# --- G. tum_state_set writes the individual @tum-* option (no rebuild/parse) ---
tum_state_set "$pane" geometry "99x50"
assert_eq "99x50"  "$(_tm show-options -p -v -t "$pane" @tum-geometry)" "G: set wrote @tum-geometry directly"
assert_eq "simple" "$(tum_state_get "$pane" util)" "G: set left util untouched (per-field, no rebuild)"

# --- H. tum_state_wipe unsets every @tum-* option ---
tum_state_wipe "$pane"
assert_eq "" "$(_tm show-options -p -v -t "$pane" @tum-util)"     "H: wipe cleared @tum-util"
assert_eq "" "$(_tm show-options -p -v -t "$pane" @tum-host)"     "H: wipe cleared @tum-host"
assert_eq "" "$(_tm show-options -p -v -t "$pane" @tum-geometry)" "H: wipe cleared @tum-geometry"
assert_eq "" "$(_tm show-options -p -v -t "$pane" @tum-layout)"   "H: wipe cleared @tum-layout"
if ! tum_state_has_prefix "$pane"; then ok "H: wiped pane no longer managed"; else fail "H: wiped pane still detected"; fi

# --- I. the field list includes session (the 0.9.0 addition) ---
assert_contains "${_TUM_STATE_FIELDS[*]}" "session"   "I: session in _TUM_STATE_FIELDS"
assert_contains "${_TUM_STATE_FIELDS[*]}" "geometry"  "I: geometry in _TUM_STATE_FIELDS"
assert_contains "${_TUM_STATE_FIELDS[*]}" "layout"    "I: layout in _TUM_STATE_FIELDS"

_tm kill-session -t "$S" 2>/dev/null || true
