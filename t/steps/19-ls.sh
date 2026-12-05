#!/usr/bin/env bash
# t/steps/19-ls.sh — Step 4.3: tum ls.
# List every utility pane across sessions with columns Utility / Layout / Host /
# Home / Slot / Geom / State, where State is shown | hidden | pushed | orphan.
# Run:  make test-19-ls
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

plan "19 — tum ls"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\nslot: 2\n' > "$XDG/tum/logs.util"
printf 'command: sleep\nargs: 3000\nslot: 3\n' > "$XDG/tum/mon.util"
tum_ensure_hidden

S="s19$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

# shown pool utility
p1="$(cmd_borrow simple)"                  # shown, host=A, home=""
# hidden owned utility
p2="$(cmd_borrow --owned --run logs)"               # owned, home=A, shown on A
cmd_flip 2 >/dev/null                      # hide -> hidden owned (host="", home=A)
# pushed pane
p3="$(cmd_borrow mon)"                     # shown pool on A
export TUM_TARGET_PANE="$p3"; cmd_push >/dev/null   # -> pushed (host="", push=1)
export TUM_TARGET_PANE="$hostA"

out="$(cmd_ls)"

# each utility appears with the right state and host/home fields
line1="$(grep '^simple ' <<<"$out")"
assert_contains "$line1" "shown" "simple: state=shown"
assert_contains "$line1" "$hostA" "simple: host=A (host column)"
assert_contains "$line1" "1" "simple: slot=1"

line2="$(grep '^logs ' <<<"$out")"
assert_contains "$line2" "hidden" "logs: state=hidden"
assert_contains "$line2" "$hostA" "logs: home=A (home column)"

line3="$(grep '^mon ' <<<"$out")"
assert_contains "$line3" "pushed" "mon: state=pushed"

# the header is present
assert_contains "$out" "Utility" "ls prints the header"
assert_contains "$out" "State" "ls prints the State column header"

# orphan: borrow from host B, then kill host B -> orphan
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"
export TUM_TARGET_PANE="$hostB"
p4="$(cmd_borrow simple)"                  # shown pool on B (host=B)
_tm_kill "$hostB"                          # kill the host -> p4's host is now dead
export TUM_TARGET_PANE="$hostA"
out2="$(cmd_ls)"
# p4 is now an orphan (host=B dead); there are two 'simple' rows — find the orphan one
orphan_line="$(grep '^simple ' <<<"$out2" | grep orphan)"
assert_contains "$orphan_line" "orphan" "orphan: a utility whose host died is labeled orphan"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"