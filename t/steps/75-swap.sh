#!/usr/bin/env bash
# t/steps/75-swap.sh — `tum swap [[out] in]` (0/1/2 model; --focus dropped, issue 16).
#
# 0-arg: swap the focused utility out, pick the incoming from every hidden pane.
# 1-arg: swap the focused utility out, bring the named/slot hidden pane in.
# 2-arg: swap <out> (a shown managed pane by name/slot) out, bring <in> in.
# The outgoing's place (geometry + side) is preserved.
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
plan "75 — tum swap (0/1/2: focused out, hidden in; --focus dropped)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/alpha.util"
printf 'command: sleep\nargs: 3000\nslot: 2\n' > "$XDG/tum/beta.util"
tum_ensure_hidden
S="s75$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- S1: 1-arg swap — focused utility out, named hidden pane in ---
alpha="$(cmd_borrow alpha)"; cmd_flip 1 >/dev/null    # alpha shown then hidden
beta="$(cmd_borrow beta)"; export TUM_TARGET_PANE="$beta"; tum_geom_capture "$beta"
bgeom="$(tum_state_get "$beta" geometry)"
swapped="$(cmd_swap alpha)"
assert_eq "$alpha" "$swapped" "S1: swap returned the incoming (alpha)"
assert_eq "" "$(tum_state_get "$beta" host)" "S1: outgoing (beta) parked/hidden"
assert_eq "$host" "$(tum_state_get "$alpha" host)" "S1: incoming (alpha) shown at host"
assert_eq "$bgeom" "$(tum_state_get "$alpha" geometry)" "S1: incoming inherited the outgoing's geometry"

# --- S2: 1-arg swap with no hidden instance of the name -> error, no change ---
rc=0; cmd_swap gamma >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "S2: swap of a name with no hidden instance exits 1"
assert_eq "$host" "$(tum_state_get "$alpha" host)" "S2: no state change (alpha still shown)"

# --- S3: 0-arg swap — pick the incoming from every hidden pane ---
# beta is hidden; alpha is the focused shown utility. `tum swap` (no arg) opens
# the picker over hidden panes (one hidden -> beta is taken directly).
export TUM_TARGET_PANE="$alpha"
printf '1\n' | cmd_swap >/dev/null 2>&1 || true
assert_eq "$host" "$(tum_state_get "$beta" host 2>/dev/null)" "S3: 0-arg swap brought the hidden pane (beta) in"
assert_eq "" "$(tum_state_get "$alpha" host 2>/dev/null)" "S3: focused outgoing (alpha) parked/hidden"

# --- S4: 2-arg swap <out> <in> — named panes, not the focused one ---
# alpha is hidden now, beta is shown. `tum swap beta alpha`: park beta, bring alpha.
cmd_swap beta alpha >/dev/null 2>&1 || true
assert_eq "$host" "$(tum_state_get "$alpha" host 2>/dev/null)" "S4: 2-arg swap brought the named incoming (alpha) in"
assert_eq "" "$(tum_state_get "$beta" host 2>/dev/null)" "S4: named outgoing (beta) parked/hidden"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
