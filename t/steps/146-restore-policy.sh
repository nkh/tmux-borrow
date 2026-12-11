#!/usr/bin/env bash
# t/steps/146-restore-policy.sh — the restore-policy override ladder:
#   --strict > per-pane @tum-restorepolicy (the .util's `restore-policy:`) >
#   server @tum-restore-policy > auto (unchanged-window rule).
# A: `restore-policy: follow` in the .util beats auto-restore in an UNCHANGED
#    window (the pane takes a fair share instead of the recorded cells).
# B: `restore-policy: restore` beats auto-follow in a CHANGED window.
# C: --strict beats a per-pane follow (restore is re-imposed).
# D: the server option beats auto (and loses to a per-pane stamp).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "146 — restore-policy override ladder"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
# Distinct utility PER SECTION (own slot): flip-by-slot can only ever match the
# intended pane — earlier sections' shown panes never collide with later ones.
printf 'command: sleep\nargs: 1000\nslot: 1\nrestore-policy: follow\n'    > "$XDG/tum/fa.util"   # A
printf 'command: sleep\nargs: 1000\nslot: 2\nrestore-policy: restore\n' > "$XDG/tum/rb.util"   # B
printf 'command: sleep\nargs: 1000\nslot: 4\nrestore-policy: follow\n'    > "$XDG/tum/fc.util"   # C
printf 'command: sleep\nargs: 1000\nslot: 3\n'                          > "$XDG/tum/nd.util"   # D
printf 'command: sleep\nargs: 1000\nslot: 5\nrestore-policy: follow\n'   > "$XDG/tum/fe.util"   # D2

# ── A: pane follow beats auto-restore (window unchanged) ─────────────────────
_tm new-session -d -s p146a -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t p146a -n w)"
export TUM_TARGET_PANE="$hostA"
pf="$(cmd_borrow fa)"
_tm resize-pane -t "$pf" -x 40
cmd_flip 1 >/dev/null                 # hide (records 40x50, window 200x50)
cmd_flip 1 >/dev/null                 # show: window UNCHANGED -> auto=restore(40); pane follow -> fair share
wA="$(_tm display-message -p -t "$pf" '#{pane_width}')"
[[ "$wA" != "40" ]] && ok "A: pane follow beats auto-restore (got $wA, not the recorded 40)" || fail "A: pane follow did not beat auto-restore (got 40)"
[ "$(_tm show-options -p -v -t "$pf" '@tum-restorepolicy')" = "follow" ] \
  && ok "A: restorepolicy stamped on the pane" || fail "A: no pane-scope restorepolicy stamp"

# ── B: pane restore beats auto-follow (window changed) ───────────────────────
_tm new-session -d -s p146b -x 200 -y 50
hostB="$(_tm new-window -P -F '#{pane_id}' -t p146b -n w)"
TUM_TARGET_PANE="$hostB" pr="$(cmd_borrow rb)"
_tm resize-pane -t "$pr" -x 40
cmd_flip 2 >/dev/null                 # hide (records 40x50, window 200x50)
_tm resize-window -t "$(_tm display-message -p -t "$hostB" '#{window_id}')" -x 160   # CHANGED
cmd_flip 2 >/dev/null                 # auto=follow; pane restore -> 40 (clamped)
wB="$(_tm display-message -p -t "$pr" '#{pane_width}')"
assert_eq "40" "$wB" "B: pane restore beats auto-follow in a changed window"

# ── C: --strict beats a pane-level follow ───────────────────────────────────
_tm new-session -d -s p146c -x 200 -y 50
hostC="$(_tm new-window -P -F '#{pane_id}' -t p146c -n w)"
TUM_TARGET_PANE="$hostC" pc="$(cmd_borrow fc)"   # fc declares follow
_tm resize-pane -t "$pc" -x 40
cmd_flip 4 >/dev/null                 # hide
# --strict as a CLI flag so BOTH impls honor it (the perl shim runs a child
# process that cannot see _TUM_OPT_STRICT; bash parses --strict into it).
cmd_flip 4 --strict >/dev/null 2>/dev/null
wC="$(_tm display-message -p -t "$pc" '#{pane_width}')"
assert_eq "40" "$wC" "C: --strict beats the pane-level follow"
# --strict in the DIRECT (sourced) bash call persists in the shell global until
# reset (tum() would clear it on entry; direct cmd_flip does not) — clear it so
# D/D2 measure the SERVER option, not a stale --strict.
_TUM_OPT_STRICT=0

# ── D: server option beats auto; pane stamp beats server ─────────────────────
_tm new-session -d -s p146d -x 200 -y 50
hostD="$(_tm new-window -P -F '#{pane_id}' -t p146d -n w)"
TUM_TARGET_PANE="$hostD" pn="$(cmd_borrow nd)"   # no declared policy
_tm resize-pane -t "$pn" -x 40
cmd_flip 3 >/dev/null                 # hide (records 40x50, window 200x50)
_tm set-option -g @tum-restore-policy follow
cmd_flip 3 >/dev/null                 # server follow beats auto-restore
wD="$(_tm display-message -p -t "$pn" '#{pane_width}')"
_tm set-option -gu @tum-restore-policy
[[ "$wD" != "40" ]] && ok "D: server follow beats auto-restore (got $wD)" || fail "D: server follow did not beat auto-restore (got 40)"
# pane stamp beats server: f (pane follow) + server restore
_tm set-option -g @tum-restore-policy restore
_tm new-session -d -s p146e -x 200 -y 50
hostE="$(_tm new-window -P -F '#{pane_id}' -t p146e -n w)"
TUM_TARGET_PANE="$hostE" pe="$(cmd_borrow fe)"
_tm resize-pane -t "$pe" -x 40
cmd_flip 5 >/dev/null
cmd_flip 5 >/dev/null                 # pane follow beats server restore
wE="$(_tm display-message -p -t "$pe" '#{pane_width}')"
_tm set-option -gu @tum-restore-policy
[[ "$wE" != "40" ]] && ok "D2: pane follow beats server restore (got $wE)" || fail "D2: pane follow did not beat server restore (got 40)"

for s in p146a p146b p146c p146d p146e; do _tm kill-session -t "$s" 2>/dev/null || true; done
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
