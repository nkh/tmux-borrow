#!/usr/bin/env bash
# t/steps/41-position.sh — Step T2: tum position (reposition a borrowed pane).
#
# tum position <right|left|top|bottom> moves the shown borrowed pane to a new
# side without restarting it (same pid); the new geometry is recorded; flip
# still works afterwards; a bad side is a usage error.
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
plan() { printf '\n== %s ==\n' "$1"; }
plan "41 — tum position (T2)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
S="s41$$"
_tm new-session -d -s "$S" -x 120 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple)"                  # shown on the right (split-window -h)
sleep 0.2
pid_before="$(_tm display-message -p -t "$pane" '#{pane_pid}')"

# --- T2.1: right -> left (same axis); process survives; geom recorded ---------
cmd_position left >/dev/null
pl="$(_tm display-message -p -t "$pane" '#{pane_left}')"
hl="$(_tm display-message -p -t "$host" '#{pane_left}')"
if (( pl < hl )); then ok "T2.1: position left -> pane left of host"; else fail "T2.1: pane should be left of host (pl=$pl hl=$hl)"; fi
pid_after="$(_tm display-message -p -t "$pane" '#{pane_pid}')"
assert_eq "$pid_before" "$pid_after" "T2.1: same process after reposition"
assert_eq "$host" "$(tum_state_get "$pane" host)" "T2.1: pane still bound to host"
assert_match "$(tum_state_get "$pane" geometry)" '^[0-9]+x[0-9]+$' "T2.1: geom recorded"

# --- T2.2: left -> bottom (cross the split axis); flip still works ------------
cmd_position bottom >/dev/null
pt="$(_tm display-message -p -t "$pane" '#{pane_top}')"
ht="$(_tm display-message -p -t "$host" '#{pane_top}')"
if (( pt > ht )); then ok "T2.2: position bottom -> pane below host (axis crossed)"; else fail "T2.2: pane should be below host (pt=$pt ht=$ht)"; fi
slot="$(tum_state_get "$pane" slot)"
cmd_flip "$slot" >/dev/null                  # hide (shown -> hidden)
assert_eq "" "$(tum_state_get "$pane" host)" "T2.2: flip hides after reposition"
cmd_flip "$slot" >/dev/null                  # show (hidden -> shown)
assert_eq "$host" "$(tum_state_get "$pane" host)" "T2.2: flip shows after reposition"

# bad side -> usage error (exit 2)
rc=0; cmd_position sideways >/dev/null 2>&1 || rc=$?
assert_eq 2 "$rc" "T2.2: bad side -> exit 2"
# nothing shown -> error
cmd_flip >/dev/null                          # hide the pane
rc=0; cmd_position left >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "T2.2: position with nothing shown -> non-zero"; else fail "T2.2: position with nothing shown should error"; fi

# --- T2.3: position keymap bindings + completion -----------------------------
# shellcheck disable=SC1091
source "$HERE/../scripts/tum-completion.bash"
COMP_WORDS=(tum pos); COMP_CWORD=1; _tum_complete
assert_contains "${COMPREPLY[*]}" "position" "T2.3: completion offers position"
_tm source-file "$HERE/../scripts/tum-bindings.conf" 2>/dev/null
for k in C-r C-l C-t C-b; do
  assert_contains "$(_tm list-keys -T tum-root "$k" 2>/dev/null)" "tum position" "T2.3: keymap binds tum-root $k -> tum position"
done

# --- T2.4: position by name skips the chooser when several are shown ---------
# simple was hidden at the end of T2.2; re-show it, then add a second shown
# utility (logs). Naming one repositions it directly; an unknown name errors.
cmd_flip "$slot" >/dev/null                                     # re-show simple
assert_eq "$host" "$(tum_state_get "$pane" host)" "T2.4: simple re-shown"
printf 'command: sleep\nargs: 2000\nslot: 2\n' > "$XDG/tum/logs.util"
cmd_borrow logs >/dev/null 2>&1                                 # second shown utility
out="$(cmd_position left simple 2>/dev/null)"
assert_eq "$pane" "$out" "T2.4: position <side> <name> targets the named utility"
rc=0; cmd_position right nosuchutil >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "T2.4: unknown name -> non-zero"; else fail "T2.4: unknown name should error"; fi

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
