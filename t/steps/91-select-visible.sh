#!/usr/bin/env bash
# t/steps/91-select-visible.sh — #12: tum select --visible-only [--show].
# --visible-only filters to SHOWN utilities (host live, not pushed) on the slot,
# regex, and no-arg paths; with it the no-arg picker spans ALL sessions (the
# default is current-window only). --show is accepted (the window switch is
# inherent in _tum_select_focus). Runs against bash and perl.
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

plan "91 — #12 tum select --visible-only / --show"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/tall.util"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/big.util"

# Session A: host + a SHOWN utility (tall, slot 1) + a HIDDEN utility (big, slot 2).
_tm new-session -d -s s91a -x 100 -y 24
hostA="$(_tm new-window -P -F '#{pane_id}' -t s91a -n w)"
export TUM_TARGET_PANE="$hostA"
shown="$(cmd_borrow tall --tag 1)"          # shown beside hostA (@tum-host=hostA)
hidden="$(cmd_borrow big --bg --tag 2)"     # hidden in the pool (@tum-host empty)

# T1: slot filter, visible — the shown utility is selectable.
out="$(cmd_select 1 --visible-only 2>/dev/null)"; rc=$?
assert_eq "0" "$rc" "T1: select 1 --visible-only (shown) succeeds"
assert_eq "$shown" "$out" "T1: focused the shown utility"

# T2: slot filter, visible — the hidden utility is filtered out (no match).
out="$(cmd_select 2 --visible-only 2>/dev/null)"; rc=$?
if [[ "$rc" -ne 0 ]]; then ok "T2: select 2 --visible-only (hidden) filtered (rc=$rc)"; else fail "T2: hidden not filtered by --visible-only"; fi

# T3: regex filter, visible — shown utility matches by name.
out="$(cmd_select tall --visible-only 2>/dev/null)"; rc=$?
assert_eq "0" "$rc" "T3: select tall --visible-only (regex, shown) succeeds"
assert_eq "$shown" "$out" "T3: focused the shown utility by regex"

# T4: regex filter, visible — hidden utility is filtered out.
out="$(cmd_select big --visible-only 2>/dev/null)"; rc=$?
if [[ "$rc" -ne 0 ]]; then ok "T4: select big --visible-only (regex, hidden) filtered (rc=$rc)"; else fail "T4: hidden not filtered by --visible-only (regex)"; fi

# T5 (baseline): without --visible-only, the hidden utility IS selectable.
out="$(cmd_select 2 2>/dev/null)"; rc=$?
assert_eq "0" "$rc" "T5: select 2 (no filter) selects the hidden utility"
assert_eq "$hidden" "$out" "T5: focused the hidden utility (no visible filter)"

# T6: --show is accepted (the window switch is inherent in focus).
out="$(cmd_select 1 --show 2>/dev/null)"; rc=$?
assert_eq "0" "$rc" "T6: --show is accepted and selects"
assert_eq "$shown" "$out" "T6: --show focused the shown utility"

# T7: no-arg + --visible-only with NO shown panes -> errors (only hidden remain).
_tm kill-pane -t "$shown" 2>/dev/null || true        # remove the shown utility; big is still hidden
out="$(cmd_select --visible-only 2>/dev/null)"; rc=$?
if [[ "$rc" -ne 0 ]]; then ok "T7: no-arg --visible-only errors when nothing is shown (rc=$rc)"; else fail "T7: no-arg --visible-only did not error when nothing shown"; fi

# T8: no-arg default (current-window) vs --visible-only (all sessions).
# Session B has a SHOWN utility; from session A's host the default picker sees
# only A's window (empty), while --visible-only spans sessions and finds B's.
_tm new-session -d -s s91b -x 100 -y 24
hostB="$(_tm new-window -P -F '#{pane_id}' -t s91b -n w)"
TUM_TARGET_PANE="$hostB"
shownB="$(cmd_borrow tall --new --tag 3)"            # shown beside hostB (session B)
TUM_TARGET_PANE="$hostA"                             # back to session A's host
out="$(cmd_select --visible-only 2>/dev/null)"; rc=$?
assert_eq "0" "$rc" "T8a: no-arg --visible-only spans sessions and finds the shown pane"
assert_eq "$shownB" "$out" "T8a: focused session B's shown utility (all-sessions)"
out="$(cmd_select 2>/dev/null)"; rc=$?
if [[ "$rc" -ne 0 ]]; then ok "T8b: no-arg default (current-window) finds nothing in A (rc=$rc)"; else fail "T8b: default picker leaked across sessions"; fi
