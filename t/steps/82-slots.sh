#!/usr/bin/env bash
# t/steps/82-slots.sh — tum_slot_for: global uniqueness (exact membership + global scan).
#
# The old code built a delimiter-free text string of taken slots and tested a
# substring glob, scanning only the host's window. So a hidden pane parked in
# another session was invisible, and a new pane here reused its slot. The fix
# scans every managed pane everywhere (list-panes -a) and tests EXACT membership
# with an associative array.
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
plan "82 — tum_slot_for global uniqueness"

S="s82$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/alpha.util"
printf 'command: sleep\nargs: 3000\n'        > "$XDG/tum/beta.util"
tum_ensure_hidden

# --- A: a hidden pane in another window keeps its slot; a new pane elsewhere
#       must NOT reuse it (the cross-session collision the old code allowed) -----
_tm new-session -d -s "$S" -x 120 -y 30
h1="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$h1"
alpha="$(cmd_borrow alpha)"               # slot 1, shown at h1
assert_eq "1" "$(tum_state_get "$alpha" slot)" "alpha got its declared slot 1"
cmd_flip 1 >/dev/null                      # hide alpha -> parked in tum-hidden, slot still 1
assert_eq "" "$(tum_state_get "$alpha" host)" "alpha hidden (parked)"

# a DIFFERENT window now borrows an auto-slot utility
h2="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w2)"
export TUM_TARGET_PANE="$h2"
beta="$(cmd_borrow beta)"                  # auto slot
bslot="$(tum_state_get "$beta" slot)"
assert_match "$bslot" '^[0-9a-z]$' "beta got a single-char slot"
[[ "$bslot" != "1" ]] \
  && ok "beta did not reuse alpha's hidden slot 1 (got $bslot)" \
  || fail "beta reused slot 1 — cross-session uniqueness broken"

# --- B: A3 — --tag is a hard request (errors if taken); .util slot: falls back ---
h3="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w3)"
export TUM_TARGET_PANE="$h3"
# --tag 1 when 1 is taken (alpha) -> ERROR (A3: --tag is a hard request, not a hint)
gamma_rc=0; cmd_borrow beta --tag 1 >/dev/null 2>&1 || gamma_rc=$?
assert_match "$gamma_rc" '^[1-9]' "--tag 1 (taken) errors instead of falling back (A3)"
# a .util file's slot: default, by contrast, is a hint -> falls back on conflict
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/gamma.util"
gamma="$(cmd_borrow gamma 2>/dev/null)"          # .util slot: 1 is taken -> auto-assign
gslot="$(tum_state_get "$gamma" slot)"
assert_match "$gslot" '^[0-9a-z]$' "gamma (.util slot:1 taken) got a single-char slot"
[[ "$gslot" != "1" ]] \
  && ok "declared-but-taken .util slot 1 fell back to $gslot (hint, not hard request)" \
  || fail "declared .util slot 1 was handed out despite being taken (substring bug)"
