#!/usr/bin/env bash
# t/steps/53-close-msg.sh — Step 7 (0.9.0): "closed" messages + pluralization.
# Verifies tum_plural and that cmd_close prints "closed N pane(s)" with correct
# singular/plural, replacing the old "killed N pane(s)".
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "53 — closed messages + tum_plural"

# --- A. tum_plural: 1 -> singular, else plural ---
assert_eq "pane"  "$(tum_plural 1 pane panes)"  "A: 1 -> singular"
assert_eq "panes" "$(tum_plural 3 pane panes)"  "A: 3 -> plural"
assert_eq "panes" "$(tum_plural 0 pane panes)"  "A: 0 -> plural"
assert_eq "panes" "$(tum_plural 2 pane panes)"  "A: 2 -> plural"

# --- B. tum_plural works for any noun ---
assert_eq "session"  "$(tum_plural 1 session sessions)"  "B: 1 session"
assert_eq "sessions" "$(tum_plural 5 session sessions)"  "B: 5 sessions"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
S="s53$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/other.util"
printf 'command: sleep\nargs: 1000\nslot: 3\n' > "$XDG/tum/third.util"
_tm new-session -d -s "$S" -x 120 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- C. closing one pane -> "closed 1 pane" (singular) ---
p1="$(cmd_borrow simple)"
out="$(tum close --all --yes 2>&1)"
assert_contains "$out" "closed 1 pane" "C: singular 'closed 1 pane'"
assert_not_contains "$out" "closed 1 panes" "C: singular has no plural"

# --- D. closing two panes -> "closed 2 panes" (plural) ---
p2="$(cmd_borrow simple)"; p3="$(cmd_borrow other)"
out2="$(tum close --all --yes 2>&1)"
assert_contains "$out2" "closed 2 panes" "D: plural 'closed 2 panes'"

# --- E. the old "killed" wording is gone ---
assert_not_contains "$out"  "killed" "E: no 'killed' in singular output"
assert_not_contains "$out2" "killed" "E: no 'killed' in plural output"

# --- F. nothing managed -> silent (0.10.0: was "nothing to close"; now empty) ---
out3="$(tum close --all --yes 2>&1)"
assert_eq "" "$out3" "F: nothing managed -> silent (no 'nothing to close' noise)"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
