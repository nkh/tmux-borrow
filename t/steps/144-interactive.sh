#!/usr/bin/env bash
# t/steps/144-interactive.sh — geometry rework U9/U10: --interactive placement:
# side cycling (o/i), focus on place, no keystroke echo, cancel restores.
# Drives the controller with send-keys exactly like 94-preview. Every wait is
# EVENT-DRIVEN (tum_wait_for polls an observable effect: banner on screen,
# geometry changed, pane gone, content landed) — a fixed `sleep` guesses how
# long a background process needs and fails whenever the guess is short, so
# this step never uses one for synchronization.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "144 — --interactive: side cycle, focus, cancel (U9)"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/top.util"
find_ph() { local win="$1" p; for p in $(_tm list-panes -t "$win" -F '#{pane_id}'); do
  _tm capture-pane -p -t "$p" 2>/dev/null | grep -q "tum preview" && { printf '%s' "$p"; return; }; done; }
# find_ph_ready <win> — find_ph, but only once the banner is on SCREEN (the
# placeholder pane exists before bash has painted the banner into it).
find_ph_ready() {
  local win="$1" p
  for p in $(_tm list-panes -t "$win" -F '#{pane_id}'); do
    if _tm capture-pane -p -t "$p" 2>/dev/null | grep -q "tum preview"; then printf '%s' "$p"; return 0; fi
  done
  return 1
}
# on_left_of <pane> <host> — true when <pane>'s left edge is left of <host>'s.
on_left_of() {
  local pl hl
  pl="$(_tm display-message -p -t "$1" '#{pane_left}' 2>/dev/null)" || return 1
  hl="$(_tm display-message -p -t "$2" '#{pane_left}' 2>/dev/null)" || return 1
  [[ "$pl" =~ ^[0-9]+$ && "$hl" =~ ^[0-9]+$ && "$pl" -lt "$hl" ]]
}
# pane_gone <win> <pane> — true when <pane> no longer exists in <win>.
pane_gone() { ! _tm list-panes -t "$1" -F '#{pane_id}' 2>/dev/null | grep -qx "$2"; }
# named_pane <win> <util> — echo the pane id carrying @tum-util=<util>, or nothing.
named_pane() { _tm list-panes -t "$1" -F '#{pane_id}	#{@tum-util}' 2>/dev/null | awk -F'\t' -v u="$2" '$2==u{print $1}'; }
# util_placed <win> <util> — true when a pane in <win> carries @tum-util=<util>
# (self-contained: tum_wait_for runs its probe in a child shell, where this
# file's functions do not exist, so the probe re-implements the check inline).
util_placed() {
  _tm list-panes -t "$1" -F '#{pane_id}	#{@tum-util}' 2>/dev/null | awk -F'\t' -v u="$2" '$2==u{found=1} END{exit !found}'
}
# ph_shows_content <win> <text> — true when some pane in <win> shows BOTH the
# controller banner and <text> (the flip -i placeholder previewing content).
ph_shows_content() {
  local p
  for p in $(_tm list-panes -t "$1" -F '#{pane_id}'); do
    if _tm capture-pane -p -t "$p" 2>/dev/null | grep -q "tum preview"; then
      _tm capture-pane -p -t "$p" 2>/dev/null | grep -q "$2" && return 0
    fi
  done
  return 1
}
# content_landed <pane> <text> — true when <text> is visible on <pane>'s screen.
content_landed() { _tm capture-pane -p -t "$1" 2>/dev/null | grep -q "$2"; }

# T1: -i alias works and side cycling moves the placeholder left
_tm new-session -d -s p144a -x 120 -y 24
host="$(_tm new-window -P -F '#{pane_id}' -t p144a -n w)"
export TUM_TARGET_PANE="$host"
win="$(_tm display-message -p -t "$host" '#{window_id}')"
cmd_borrow top -i >/dev/null 2>&1 & pid=$!
tum_wait_for "T1: the interactive placeholder to appear" 10 find_ph_ready "$win" || { _tm kill-session -t p144a 2>/dev/null; exit 1; }
ph="$(find_ph "$win")"
assert_match "$ph" '^%[0-9]+$' "T1: -i opens the placeholder"
_tm send-keys -t "$ph" o      # cycle to the LEFT side
# the move is the event: poll geometry until the placeholder is left of the host
tum_wait_for "T1: 'o' to move the placeholder to the left side" 5 on_left_of "$ph" "$host"
pl="$(_tm display-message -p -t "$ph" '#{pane_left}')"
hl="$(_tm display-message -p -t "$host" '#{pane_left}')"
[[ "$pl" -lt "$hl" ]] && ok "T1: 'o' cycled the placeholder to the left" || fail "T1: side cycling did nothing (pl=$pl hl=$hl)"
_tm send-keys -t "$ph" Enter
wait "$pid" 2>/dev/null
# the place is the event: the utility pane (with @tum-util=top) exists in the window
tum_wait_for "T1: Enter to place the utility pane" 5 util_placed "$win" top
upane="$(named_pane "$win" top)"
assert_match "$upane" '^%[0-9]+$' "T1: Enter placed the utility"
upl="$(_tm display-message -p -t "$upane" '#{pane_left}')"
[[ "$upl" -lt "$hl" ]] && ok "T1: placed on the chosen side (left)" || fail "T1: placed on the wrong side"
assert_eq "$upane" "$(_tm display-message -p -t "$win" '#{pane_id}')" "T1: focus landed on the placed pane"
# T2: cancel leaves the window bit-identical
_tm new-session -d -s p144b -x 120 -y 24
host2="$(_tm new-window -P -F '#{pane_id}' -t p144b -n w)"
TUM_TARGET_PANE="$host2"
win2="$(_tm display-message -p -t "$host2" '#{window_id}')"
before="$(_tm list-panes -t "$win2" -F '#{pane_id}')"
cmd_borrow top --interactive >/dev/null 2>&1 & pid=$!
tum_wait_for "T2: the interactive placeholder to appear" 10 find_ph_ready "$win2" || { _tm kill-session -t p144b 2>/dev/null; exit 1; }
ph2="$(find_ph "$win2")"
_tm send-keys -t "$ph2" q
wait "$pid" 2>/dev/null
# cancel restoring the window is the event: the placeholder pane is GONE
tum_wait_for "T2: cancel to remove the placeholder" 5 pane_gone "$win2" "$ph2"
after="$(_tm list-panes -t "$win2" -F '#{pane_id}')"
assert_eq "$before" "$after" "T2: cancel removes the placeholder (window restored)"
# T3: flip -i previews the hidden pane's LIVE CONTENT under the banner (U9):
# a utility with distinctive screen text is hidden, then flip -i's placeholder
# must show BOTH the controller banner and a replay of that text — you see
# WHAT you are placing, not just where. Enter then places the real pane.
printf 'command: sh\nargs: -c "echo CONTENTSNAP-4242; sleep 1000"\nslot: 9\n' > "$XDG/tum/csnap.util"
_tm new-session -d -s p144c -x 120 -y 24
host3="$(_tm new-window -P -F '#{pane_id}' -t p144c -n w)"
TUM_TARGET_PANE="$host3"
cp="$(cmd_borrow csnap)"
tum_wait_for "T3: the utility's screen text to land" 5 content_landed "$cp" CONTENTSNAP-4242
cmd_flip 9 >/dev/null           # hide it (content stays in the lot)
cmd_flip -i >/dev/null 2>&1 & pid=$!
win3="$(_tm display-message -p -t "$host3" '#{window_id}')"
tum_wait_for "T3: flip -i's placeholder to show the captured content" 10 ph_shows_content "$win3" CONTENTSNAP-4242
ph3="$(find_ph "$win3")"
assert_match "$ph3" '^%[0-9]+$' "T3: flip -i opens a placeholder"
assert_contains "$(_tm capture-pane -p -t "$ph3")" 'CONTENTSNAP-4242' "T3: placeholder previews the hidden pane's content"
_tm send-keys -t "$ph3" Enter
wait "$pid" 2>/dev/null
# the real pane showing its content again is the event
tum_wait_for "T3: the placed pane to show its live content" 5 content_landed "$cp" CONTENTSNAP-4242
assert_contains "$(_tm capture-pane -p -t "$cp")" 'CONTENTSNAP-4242' "T3: placed pane shows its live content"
rm -rf "$XDG"
