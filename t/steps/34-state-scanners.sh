#!/usr/bin/env bash
# t/steps/34-state-scanners.sh — Step A4: batch scanners read @tum-state.
#
# A managed pane is found by the list-panes scanners whether or not its title
# has been clobbered: tum ls lists it, tum flip <slot> hides/shows it, tum
# resolve reuses the hidden instance, and tum check reports the orphan — all
# reading the pane-scope @tum-state option (the sole store; the title is never
# consulted).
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
plan "34 — scanners read @tum-state (title irrelevant) (A4)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden
S="s34$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple)"          # managed; option + title set; slot 1

# clobber the title (simulate a curses app re-asserting its own title)
_tm select-pane -t "$pane" -T "APP-TITLE"
assert_eq "APP-TITLE" "$(_tm display-message -p -t "$pane" '#{pane_title}')" "title was clobbered"

# tum ls (scanner) still lists the pane by its real util, not the clobbered title
ls_out="$(cmd_ls)"
assert_contains "$ls_out" "simple" "ls lists the clobbered pane (scanner reads @tum-state)"
assert_not_contains "$ls_out" "APP-TITLE" "ls does not show the clobbered title"

# tum flip <slot> finds slot 1 via the option and hides it (before any heal)
out="$(cmd_flip 1)"
assert_eq "$pane" "$(printf '%s' "$out" | head -1)" "flip 1 hides the clobbered pane (slot found via option)"
assert_eq "" "$(tum_state_get "$pane" host)" "flip hid the pane (host cleared)"

# tum flip <slot> shows it again
cmd_flip 1 >/dev/null
assert_eq "$host" "$(tum_state_get "$pane" host)" "flip 1 re-shows the pane (bound to host)"

# tum resolve (borrow reuse) finds the hidden instance via the option
cmd_flip 1 >/dev/null                 # hide again
export TUM_TARGET_PANE="$host"
pane2="$(cmd_borrow simple)"          # should reuse the hidden instance, not create
assert_eq "$pane" "$pane2" "borrow reuses the hidden instance (resolve via option)"

# tum check: orphan after killing the host, with the utility title clobbered
S3="s34c$$"
_tm new-session -d -s "$S3" -x 100 -y 30
hostC="$(_tm new-window -P -F '#{pane_id}' -t "$S3" -n w)"
export TUM_TARGET_PANE="$hostC"
paneC="$(cmd_borrow simple)"
_tm select-pane -t "$paneC" -T "CLOBBERED-C"   # clobber; no tum op heals it before check
_tm kill-pane -t "$hostC"
chk="$(cmd_check 2>/dev/null)"; rc=$?
assert_contains "$chk" "simple" "check lists the orphan despite the clobbered title"
if [[ "$rc" -ne 0 ]]; then ok "check returns non-zero (orphan found)"; else fail "check should be non-zero for an orphan"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$S3" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
