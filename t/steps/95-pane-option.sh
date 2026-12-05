#!/usr/bin/env bash
# t/steps/95-pane-option.sh — FEAT-4: --pane <index> and --pane-id <id>.
# --pane <index>   a 0-based pane index in the current window (what you see in
#                 `tmux list-panes` as the leading `N:`); the dispatcher resolves
#                 it to a pane id via list-panes.
# --pane-id <id>   a tmux pane id like %5 (stable across the session).
# Both resolve to _TUM_OPT_PANE (the id); the eight commands adopt/flip/push/pop/
# break/position/tag/close read it. Every other command rejects both with exit 2.
# Run:  make test-95-pane-option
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

plan "95 — --pane <index> / --pane-id <id> (FEAT-4)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden

S="s95$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"
export TUM_TARGET_PANE="$hostA"

# --- A. unsupported commands reject BOTH --pane and --pane-id (exit 2 + msg) ---
for c in borrow ls complete toggle status check; do
  tum "$c" --pane-id %5 >/dev/null 2>&1; rc=$?
  assert_eq 2 "$rc" "$c: --pane-id exits 2"
  assert_contains "$(tum "$c" --pane-id %5 2>&1)" "tum $c: --pane is not supported" "$c: --pane-id standard message"
  tum "$c" --pane 0 >/dev/null 2>&1; rc=$?
  assert_eq 2 "$rc" "$c: --pane exits 2"
  assert_contains "$(tum "$c" --pane 0 2>&1)" "tum $c: --pane is not supported" "$c: --pane standard message"
done

# --- B. value validation -------------------------------------------------------
# --pane (index): no value, non-numeric, and an id-shape value (points to --pane-id)
tum flip --pane >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "--pane with no value exits 2"
assert_contains "$(tum flip --pane 2>&1)" "needs a pane index" "--pane no value: message"
tum flip --pane notanid >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "--pane with a non-numeric value exits 2"
assert_contains "$(tum flip --pane notanid 2>&1)" "needs a pane index" "--pane bad value: message"
tum flip --pane %5 >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "--pane with an id-shape value exits 2 (use --pane-id)"
assert_contains "$(tum flip --pane %5 2>&1)" "needs a pane index" "--pane %5: points to --pane-id"
# --pane-id: no value, non-%N
tum flip --pane-id >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "--pane-id with no value exits 2"
assert_contains "$(tum flip --pane-id 2>&1)" "needs a pane id" "--pane-id no value: message"
tum flip --pane-id notanid >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "--pane-id with a non-%N value exits 2"
assert_contains "$(tum flip --pane-id notanid 2>&1)" "needs a pane id like %5" "--pane-id bad value: message"
# --pane index out of range
tum flip --pane 999 >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "--pane index out of range exits 2"
assert_contains "$(tum flip --pane 999 2>&1)" "out of range" "--pane oob: message"

# --- C. the eight supporting commands accept --pane-id (no "not supported") -----
# (they reach the handler; %999999 does not exist -> "does not exist", a different
#  message — never "not supported".)
for c in adopt flip push pop break position tag close; do
  out="$(tum "$c" --pane-id %999999 2>&1)"
  assert_not_contains "$out" "not supported" "$c: --pane-id accepted (no not-supported error)"
done

# --- D. positive: --pane-id <id> acts on that exact pane -----------------------
p1="$(tum borrow simple)"
assert_eq "" "$(tum_state_get "$p1" geometry 2>/dev/null)" "borrowed p1 (geom not yet captured)"

# flip --pane-id hides, then shows
h="$(tum flip --pane-id "$p1")"
assert_eq "$p1" "$h" "flip --pane-id hid the named pane"
assert_eq "" "$(tum_state_get "$p1" host)" "flip --pane-id hide: host cleared"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p1" '#{session_name}')" "flip --pane-id hide: in hidden session"
s="$(tum flip --pane-id "$p1")"
assert_eq "$p1" "$s" "flip --pane-id showed the named pane"
assert_eq "$hostA" "$(tum_state_get "$p1" host)" "flip --pane-id show: host restored"

# leading form behaves the same as trailing
h2="$(tum --pane-id "$p1" flip)"
assert_eq "$p1" "$h2" "leading --pane-id flip works"
assert_eq "" "$(tum_state_get "$p1" host)" "leading --pane-id flip hide: host cleared"
tum --pane-id "$p1" flip >/dev/null 2>&1   # show it again

# tag --pane-id <id> <slot>: retag the explicit pane
tum tag --pane-id "$p1" 7 >/dev/null 2>&1
assert_eq "7" "$(tum_state_get "$p1" slot)" "tag --pane-id: slot set to 7"

# position --pane-id <id> <side>: reposition the explicit pane (rc 0, still managed)
tum position --pane-id "$p1" left >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "position --pane-id left: exits 0"
assert_eq "simple" "$(tum_state_get "$p1" util)" "position --pane-id: pane still managed"

# push --pane-id / pop --pane-id: the explicit pane onto / off the stack
tum push --pane-id "$p1" >/dev/null 2>&1
assert_match "$(tum_state_get "$p1" push)" '^[0-9]+$' "push --pane-id: push seq set"
assert_eq "" "$(tum_state_get "$p1" host)" "push --pane-id: host cleared"
tum pop --pane-id "$p1" >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "pop --pane-id: exits 0"
assert_eq "" "$(tum_state_get "$p1" push)" "pop --pane-id: push seq consumed"
assert_eq "$hostA" "$(tum_state_get "$p1" host)" "pop --pane-id: rejoined to host"
tum pop --pane-id "$p1" >/dev/null 2>&1; rc=$?
assert_eq 1 "$rc" "pop --pane-id on a non-pushed pane: exits 1"

# close --pane-id <id>: close the explicit pane. `tum borrow --run simple` so p2
# is FRESH (a plain `tum borrow simple` would reuse the shown p1).
p2="$(tum borrow --run simple)"
out="$(tum close --pane-id "$p2")"
assert_contains "$out" "closed 1 pane" "close --pane-id: closed message"
_tm list-panes -t "$p2" >/dev/null 2>&1; rc=$?
assert_eq 1 "$rc" "close --pane-id: pane is gone"

# break --pane-id <id>: promote the explicit pane to its own window
win="$(tum break --pane-id "$p1")"
assert_match "$win" '^@[0-9]+$' "break --pane-id: printed a window id (@N)"
tum_state_has_prefix "$p1"; rc=$?
assert_eq 1 "$rc" "break --pane-id: pane no longer tum-managed"

# --- E. --pane <index> resolves to the pane id at that index in the window ------
# Set up a fresh window: an unmanaged host + a borrowed pane, then adopt the host
# by its index, and flip a borrowed pane by its index.
S2="s95idx$$"
_tm new-session -d -s "$S2" -x 200 -y 50
ihost="$(_tm new-window -P -F '#{pane_id}' -t "$S2" -n i)"
export TUM_TARGET_PANE="$ihost"
ip="$(tum borrow simple)"            # borrowed pane beside ihost
# ihost's window now has two panes: ihost (unmanaged) + ip (managed). Get ip's index.
ip_idx="$(_tm display-message -p -t "$ip" '#{pane_index}')"
assert_match "$ip_idx" '^[0-9]+$' "index of the borrowed pane is a number"

# flip --pane <index> resolves to the same pane as --pane-id <id>. NB: an index
# is window-local — once hidden, the pane leaves the window, so the SHOW step
# uses the stable --pane-id (a hidden pane has no index in the host window).
tum flip --pane "$ip_idx" >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$ip" host)" "flip --pane <index>: hid the pane at that index"
tum flip --pane-id "$ip" >/dev/null 2>&1
assert_eq "$ihost" "$(tum_state_get "$ip" host)" "flip --pane-id: showed it again (hidden panes have no window index)"

# adopt --pane <index>: adopt the host pane (unmanaged) by its index
ihost_idx="$(_tm display-message -p -t "$ihost" '#{pane_index}')"
ap="$(tum adopt --pane "$ihost_idx")"
assert_eq "$ihost" "$ap" "adopt --pane <index>: adopted the pane at that index"
tum_state_has_prefix "$ihost"; rc=$?
assert_eq 0 "$rc" "adopt --pane <index>: pane is now managed"

# adopt --pane-id <id> works too (and refuses an already-managed pane)
tum adopt --pane-id "$ip" >/dev/null 2>&1; rc=$?
assert_eq 1 "$rc" "adopt --pane-id on a managed pane: exits 1 (already managed)"

# adopt --pane + --others is mutually exclusive
tum adopt --pane 0 --others >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "adopt --pane + --others: exits 2 (mutually exclusive)"

# --- F. leading --pane <index> behaves the same as trailing --------------------
tum --pane "$ip_idx" flip >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$ip" host)" "leading --pane <index> flip: hid the pane"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$S2" 2>/dev/null || true
