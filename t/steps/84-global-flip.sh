#!/usr/bin/env bash
# t/steps/84-global-flip.sh — issue 22: `tum flip <slot>` is global (slots are
# globally unique). A pool pane shown on host A is flipped (hidden) from host B;
# flipping the slot again from B shows it on B. An owned pane flipped from a
# non-home host is denied.
#
# Run:  make test-84-global-flip
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "84 — flip <slot> is global (issue 22)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/alpha.util"
tum_ensure_hidden
S="s84$$"
_tm new-session -d -s "$S" -x 160 -y 40
hA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n A)"
hB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n B)"

# pool pane shown on A; flip its slot from B -> hidden globally
export TUM_TARGET_PANE="$hA"
p="$(cmd_borrow simple)"
slot="$(tum_state_get "$p" slot)"
export TUM_TARGET_PANE="$hB"
cmd_flip "$slot" >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$p" host)" "pool pane hidden globally by flip <slot> from another host"

# flip the slot again from B -> shown on B (re-bound to B)
cmd_flip "$slot" >/dev/null 2>&1
assert_eq "$hB" "$(tum_state_get "$p" host)" "hidden pool pane shown on B by flip <slot>"

# owned pane on A; flip its slot from B -> denied (owned by another host)
export TUM_TARGET_PANE="$hA"
pa="$(cmd_borrow --owned alpha)"
aslot="$(tum_state_get "$pa" slot)"
export TUM_TARGET_PANE="$hB"
rc=0; cmd_flip "$aslot" >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "owned pane flip from a non-home host is denied"
assert_eq "$hA" "$(tum_state_get "$pa" host)" "owned pane untouched (still shown on its home)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
