#!/usr/bin/env bash
# t/steps/77-toggle.sh — toggle option parsing (-n/--new, -P/--picker) + flip/toggle separation.
#
# `tum toggle <name> -n` creates an owned instance (home=host). `-P/--picker` is
# accepted (toggle is single-slot, so no chooser). flip leaves toggle panes
# alone: `tum flip <slot>` does not act on a toggle pane, and the toggle pane is
# not a flip candidate — `tum toggle` owns its show/hide.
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
plan "77 — toggle options (-n, -P) + flip/toggle separation"

S="s77$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/alpha.util"
tum_ensure_hidden

_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
tid="tum-toggle-${host#%}"

# --- T1: toggle <name> -n creates an OWNED instance (home=host) ---
tpane="$(cmd_toggle alpha -n)"
assert_match "$tpane" '^%[0-9]+$' "toggle -n creates a pane"
assert_eq "alpha" "$(tum_state_get "$tpane" util)" "toggle -n named utility"
assert_eq "$host"  "$(tum_state_get "$tpane" home)" "toggle -n is owned (home=host)"
assert_eq "$tid"   "$(tum_state_get "$tpane" session)" "toggle -n pane stamped with toggle session"

# --- T2: -P/--picker is accepted (no error; single-slot, no chooser) ---
cmd_toggle >/dev/null 2>&1 || true            # hide the toggle pane
cmd_toggle -P >/dev/null 2>&1 || true         # show it; -P consumed, no chooser
assert_eq "$host" "$(tum_state_get "$tpane" host)" "toggle -P shows the pane (flag accepted)"

# --- T3: flip/toggle separation — flip does not act on a toggle pane ---
cmd_toggle >/dev/null 2>&1 || true            # hide the toggle pane (parked in tum-toggle-<host>)
tslot="$(tum_state_get "$tpane" slot)"
rc=0; cmd_flip "$tslot" >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "flip <toggle-slot> skips the toggle pane (rc non-zero)"
assert_eq "" "$(tum_state_get "$tpane" host)" "toggle pane stays hidden after flip <slot>"
# tum toggle still owns it — shows the pane flip left alone
cmd_toggle >/dev/null 2>&1 || true
assert_eq "$host" "$(tum_state_get "$tpane" host)" "tum toggle shows the pane flip left alone"

# --- T4: context-aware flip does not hide a focused toggle pane ---
# (the pane is shown from T3's last `tum toggle`; focus it and flip)
export TUM_TARGET_PANE="$tpane"
rc=0; cmd_flip >/dev/null 2>&1 || rc=$?        # context-aware flip
assert_eq 1 "$rc" "context-aware flip does not hide a focused toggle pane"
assert_eq "$host" "$(tum_state_get "$tpane" host)" "focused toggle pane not hidden by flip"
