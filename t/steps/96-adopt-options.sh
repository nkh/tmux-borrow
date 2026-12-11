#!/usr/bin/env bash
# t/steps/96-adopt-options.sh — Step C4 (0.10.0): tum adopt --others / --hide / -o.
# --others (alias of --window) adopts the window's other panes as a group.
# --hide parks the adopted pane(s) hidden (tum_park, host-independent).
# -o/--output <path> writes the .util to <path>; with no name, derives it from
# the basename (so `tum adopt -o ./editor.util` names the utility "editor").
# Run:  make test-96-adopt-options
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

plan "96 — tum adopt --others / --hide / -o (C4)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
TMP="$(mktemp -d)"
S="s96$$"
_tm new-session -d -s "$S" -x 200 -y 50

# --- A. --hide parks the adopted pane hidden (single-pane, named) ------------
named="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n nm 'sleep 1000')"
sleep 0.3
export TUM_TARGET_PANE="$named"
imp="$(cmd_adopt --hide db)"
assert_eq "$named" "$imp" "A: adopt --hide db returns the pane"
assert_eq "adopted-named" "$(tum_state_get "$named" src)" "A: src=adopted-named"
assert_eq "db" "$(tum_state_get "$named" util)" "A: util=db"
assert_eq "" "$(tum_state_get "$named" host)" "A: --hide cleared host (parked)"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$named" '#{session_name}')" "A: --hide moved pane to the hidden session"
[[ -f "$XDG/tum/db.util" ]] && ok "A: db.util written (default path)" || fail "A: db.util not written"

# --- B. -o/--output writes the .util to <path> (named, explicit name) ---------
named2="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n nm2 'sleep 2000')"
sleep 0.3
export TUM_TARGET_PANE="$named2"
cmd_adopt myutil -o "$TMP/myutil.util" >/dev/null
assert_eq "myutil" "$(tum_state_get "$named2" util)" "B: util=myutil (name taken from arg)"
[[ -f "$TMP/myutil.util" ]] && ok "B: .util written to -o path" || fail "B: .util not at -o path"
[[ ! -f "$XDG/tum/myutil.util" ]] && ok "B: default path NOT used when -o given" || fail "B: default path written despite -o"
# the captured file is a real definition
parsed="$(tum_defs_parse "$TMP/myutil.util")"
assert_eq "sleep" "$(tum_defs_get command <<<"$parsed")" "B: -o file has command captured"

# --- C. -o/--output derives the name from the basename (no name given) -------
named3="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n nm3 'sleep 3000')"
sleep 0.3
export TUM_TARGET_PANE="$named3"
cmd_adopt -o "$TMP/editor.util" >/dev/null
assert_eq "editor" "$(tum_state_get "$named3" util)" "C: util=editor (derived from basename)"
[[ -f "$TMP/editor.util" ]] && ok "C: editor.util written to -o path" || fail "C: editor.util not written"

# --- D. -o with no value / anon+o are rejected (parse-time) ------------------
tum adopt -o >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "D: adopt -o (no path) exits 2"
assert_contains "$(tum adopt -o 2>&1)" "needs a path" "D: adopt -o (no path) message"
tum adopt --bogus >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "D: adopt --bogus exits 2"
assert_contains "$(tum adopt --bogus 2>&1)" "unknown option" "D: adopt --bogus message"
# -o on an anon adopt (no name) is not "derive name" — anon writes no .util, so
# an explicit anon adopt with -o and no name derives the name (named path), but
# a truly anon adopt (-o with a path that has no usable name) errors. The empty
# basename case:
tum adopt -o "$TMP/.util" >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "D: adopt -o with a .util-only basename exits 2 (no usable name)"

# --- E. --others adopts the window's other panes as a group ------------------
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n host)"
export TUM_TARGET_PANE="$host"
# split two extra panes into the host's window (the focused host is the anchor)
otherA="$(_tm split-window -d -t "$host" -P -F '#{pane_id}' 'sleep 4000')"
otherB="$(_tm split-window -d -t "$host" -P -F '#{pane_id}' 'sleep 5000')"
sleep 0.3
gslot="$(cmd_adopt --others 2>/dev/null)"
assert_match "$gslot" '^[0-9a-z]$' "E: --others returns a group slot"
tum_state_has_prefix "$otherA"; rc=$?
assert_eq 0 "$rc" "E: other pane A adopted (managed)"
tum_state_has_prefix "$otherB"; rc=$?
assert_eq 0 "$rc" "E: other pane B adopted (managed)"
assert_eq "$gslot" "$(tum_state_get "$otherA" layout | sed 's/.*://')" "E: both members share the group slot"

# --- F. --others --hide parks every member -----------------------------------
host2="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n host2)"
export TUM_TARGET_PANE="$host2"
mA="$(_tm split-window -d -t "$host2" -P -F '#{pane_id}' 'sleep 6000')"
mB="$(_tm split-window -d -t "$host2" -P -F '#{pane_id}' 'sleep 7000')"
sleep 0.3
cmd_adopt --others --hide >/dev/null 2>&1
for p in "$mA" "$mB"; do
  assert_eq "" "$(tum_state_get "$p" host)" "F: --others --hide cleared host on $p"
  assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p" '#{session_name}')" "F: member $p parked in hidden session"
done

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG" "$TMP"
