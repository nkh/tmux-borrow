#!/usr/bin/env bash
# t/steps/94-preview.sh — #28: borrow --preview (place / cancel / too-small).
# --preview splits an empty placeholder running a tum-controlled modal loop
# (hjkl move, Enter place, q/Esc cancel). Enter re-splits the host with the real
# utility at the chosen geometry + stamps state; cancel removes the placeholder
# and restores the window (no @tum-* cruft). A too-small place warns (#29).
# Runs against bash and perl.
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

plan "94 — #28 borrow --preview (place / cancel / too-small)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n'               > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nmin-size: 50\n'  > "$XDG/tum/tall.util"

# find_ph <win> -> the placeholder pane id (the one showing the "tum preview" marker)
find_ph() {
  local win="$1" p
  for p in $(_tm list-panes -t "$win" -F '#{pane_id}'); do
    _tm capture-pane -p -t "$p" 2>/dev/null | grep -q "tum preview" && { printf '%s' "$p"; return; }
  done
}

# T1: PLACE — Enter places the utility; state is stamped at fill (not at split).
_tm new-session -d -s p1 -x 120 -y 24
host="$(_tm new-window -P -F '#{pane_id}' -t p1 -n w)"
export TUM_TARGET_PANE="$host"
cmd_borrow top --preview >/dev/null 2>&1 & pid=$!
sleep 0.7
win="$(_tm display-message -p -t "$host" '#{window_id}')"
ph="$(find_ph "$win")"
assert_match "$ph" '^%[0-9]+$' "T1: preview opens an empty placeholder with the marker"
_tm send-keys -t "$ph" Enter
wait "$pid" 2>/dev/null; sleep 0.5
upane="$(_tm list-panes -t "$win" -F '#{pane_id}	#{@tum-util}' | awk -F'\t' '$2=="top"{print $1}')"
assert_match "$upane" '^%[0-9]+$' "T1: Enter placed the utility (pane exists)"
assert_eq "top" "$(tum_state_get "$upane" util)" "T1: state stamped at fill (@tum-util=top)"

# T2: CANCEL — q removes the placeholder and restores the window (no cruft).
_tm new-session -d -s p2 -x 120 -y 24
host2="$(_tm new-window -P -F '#{pane_id}' -t p2 -n w)"
TUM_TARGET_PANE="$host2"
win2="$(_tm display-message -p -t "$host2" '#{window_id}')"
before="$(_tm list-panes -t "$win2" -F '#{pane_id}' | wc -l | tr -d ' ')"
cmd_borrow top --preview >/dev/null 2>&1 & pid=$!
sleep 0.7
ph2="$(find_ph "$win2")"
assert_match "$ph2" '^%[0-9]+$' "T2: preview opens an empty placeholder"
_tm send-keys -t "$ph2" q
wait "$pid" 2>/dev/null; sleep 0.5
after="$(_tm list-panes -t "$win2" -F '#{pane_id}' | wc -l | tr -d ' ')"
assert_eq "$before" "$after" "T2: cancel removes the placeholder (window restored)"
assert_eq "" "$(tum_state_get "$host2" util)" "T2: cancel leaves no @tum-* cruft (host stays clean)"

# T3: TOO-SMALL — placing into a pane below min-size: warns (via #29's predicate).
_tm new-session -d -s p3 -x 120 -y 10
host3="$(_tm new-window -P -F '#{pane_id}' -t p3 -n w)"
TUM_TARGET_PANE="$host3"
err="$(mktemp)"
cmd_borrow tall --preview >/dev/null 2>"$err" & pid=$!
sleep 0.7
win3="$(_tm display-message -p -t "$host3" '#{window_id}')"
ph3="$(find_ph "$win3")"
_tm send-keys -t "$ph3" Enter
wait "$pid" 2>/dev/null; sleep 0.5
assert_contains "$(cat "$err")" "too small" "T3: too-small warning fires on place (min-size:)"
rm -f "$err"
