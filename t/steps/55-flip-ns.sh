#!/usr/bin/env bash
# t/steps/55-flip-ns.sh — Step 9 (0.9.0): flip rewrite (multi-target, name, --picker).
# Verifies name-based flip (hide shown / show hidden), multi-target flip,
# ns:util flip, and the --picker flag. The legacy slot-based flip is preserved
# as a fallback (covered by the existing 13-flip-slot / 14-flip-context tests).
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
plan "55 — flip rewrite (multi-target, name, ns:util, --picker)"

S="s55$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
_tm new-session -d -s "$S" -x 140 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- A. name-based flip hides a shown pane ---
p_top="$(cmd_borrow top)"
tum_state_set "$p_top" layout "dev:"        # namespace it as dev:top
out="$(tum flip top 2>&1)"
assert_eq "$p_top" "$(printf '%s' "$out" | head -1)" "A: flip top returns the pane"
assert_eq "" "$(tum_state_get "$p_top" host)" "A: flip top hid the pane (host empty)"

# --- B. name-based flip shows a hidden pane ---
out2="$(tum flip top 2>&1)"
assert_eq "$host" "$(tum_state_get "$p_top" host)" "B: flip top showed the pane again"

# --- C. ns:util flip resolves the namespaced pane ---
tum flip dev:top >/dev/null 2>&1            # hide it
assert_eq "" "$(tum_state_get "$p_top" host)" "C: ns:util flip hid dev:top"
tum flip dev:top >/dev/null 2>&1            # show it
assert_eq "$host" "$(tum_state_get "$p_top" host)" "C: ns:util flip showed dev:top"

# --- D. multi-target flip hides two panes at once ---
p_logs="$(cmd_borrow logs)"
tum flip top logs >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$p_top" host)"  "D: multi-target hid top"
assert_eq "" "$(tum_state_get "$p_logs" host)" "D: multi-target hid logs"

# --- E. multi-target flip shows two panes at once ---
tum flip top logs >/dev/null 2>&1
assert_eq "$host" "$(tum_state_get "$p_top" host)"  "E: multi-target showed top"
assert_eq "$host" "$(tum_state_get "$p_logs" host)" "E: multi-target showed logs"

# --- F. --picker with no target flips the single flippable pane ---
_tm_kill "$p_logs"; tum_state_wipe "$p_logs"   # remove logs, leaving only top shown
assert_eq "$host" "$(tum_state_get "$p_top" host)" "F: top still shown before --picker"
_TUM_OPT_PICKER=1 cmd_flip >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$p_top" host)" "F: --picker flipped the single shown pane"

# --- G. flip on an unknown name -> falls back to slot logic / errors cleanly ---
tum flip zzzNoSuch >/dev/null 2>&1; rc=$?
[[ $rc -ne 0 ]] && ok "G: unknown name flip errors (rc=$rc)" || fail "G: unknown name should error"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
