#!/usr/bin/env bash
# t/steps/45-cli-overrides.sh — CLI overrides: -f/--profile, --tag/--slot,
# --set key=value, --position, and the runtime `tum tag` command.
# Run:  make test-45-cli-overrides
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

plan "45 — CLI overrides (--tag/--set/--position/-f) + tum tag"

# self-contained defs dir; sleep is always present and stays alive
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: false\n'                     > "$XDG/tum/broken.util"   # would exit; --set fixes it

# a profile file OUTSIDE the config dir (not discoverable by tum_defs_path)
PROFDIR="$(mktemp -d)"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$PROFDIR/prof.util"

mkhost() {  # mkhost <tag> -> echo host pane id; session s41<tag>PID
  local tag="$1"; local S="s41${tag}$$"
  _tm new-session -d -s "$S" -x 100 -y 30
  _tm new-window -P -F '#{pane_id}' -t "$S" -n w
}
killhost() { local tag="$1"; _tm kill-session -t "s41${tag}$$" 2>/dev/null || true; }

# --- A. --tag AFTER the name (the user's exact example: tum borrow top --tag t) ---
host="$(mkhost a)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple --tag t)"
assert_match "$pane" '^%[0-9]+$' "A: borrow simple --tag t returns a pane"
assert_eq "t"      "$(tum_state_get "$pane" slot)" "A: slot=t (--tag after name)"
assert_eq "simple" "$(tum_state_get "$pane" util)" "A: util=simple"
killhost a

# --- B. --tag BEFORE the name (same option, other side of the name) ---
host="$(mkhost b)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow --tag t simple)"
assert_eq "t" "$(tum_state_get "$pane" slot)" "B: slot=t (--tag before name)"
killhost b

# --- C. -f <file> borrow (no name) — loads a .util by path, name from basename ---
host="$(mkhost c)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow -f "$PROFDIR/prof.util")"
assert_match "$pane" '^%[0-9]+$' "C: -f file returns a pane"
assert_eq "prof" "$(tum_state_get "$pane" util)" "C: util=prof (basename of -f file)"
assert_eq "1"    "$(tum_state_get "$pane" slot)" "C: slot=1 (from the file)"
killhost c

# --- D. bare file path as the name (auto-detect) ---
host="$(mkhost d)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow "$PROFDIR/prof.util")"
assert_eq "prof" "$(tum_state_get "$pane" util)" "D: util=prof (bare path auto-load)"
killhost d

# --- E. --set overrides command/args (broken.util command=false -> sleep 1000) ---
host="$(mkhost e)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow --set command=sleep --set args=1000 broken)"
sleep 0.3
assert_eq "broken" "$(tum_state_get "$pane" util)" "E: util=broken"
assert_eq "sleep"  "$(_tm display-message -p -t "$pane" '#{pane_current_command}')" "E: runs overridden sleep"
killhost e

# --- F. --position left creates the pane (side logic shared with _tum_create_member) ---
host="$(mkhost f)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple --position left)"
assert_match "$pane" '^%[0-9]+$' "F: borrow --position left returns a pane"
assert_eq "simple" "$(tum_state_get "$pane" util)" "F: util=simple"
assert_eq "$(_tm display-message -p -t "$host" '#{window_id}')" \
          "$(_tm display-message -p -t "$pane" '#{window_id}')" "F: pane shares the host's window"
killhost f

# --- G. runtime `tum tag` retags the shown borrowed pane ---
host="$(mkhost g)"; export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow simple)"              # slot=1 (from file)
assert_eq "1" "$(tum_state_get "$pane" slot)" "G: initial slot=1"
retagged="$(cmd_tag z)"                  # host focused; tum_target resolves the shown pane
assert_eq "$pane" "$retagged" "G: cmd_tag targeted the borrowed pane"
assert_eq "z" "$(tum_state_get "$pane" slot)" "G: slot=z after cmd_tag"
killhost g

# --- H. dispatcher global -f: `tum -f file borrow` re-injects as cmd_borrow -f file ---
host="$(mkhost h)"; export TUM_TARGET_PANE="$host"
pane="$(tum -f "$PROFDIR/prof.util" borrow)"
assert_eq "prof" "$(tum_state_get "$pane" util)" "H: dispatcher -f re-injection works"
killhost h

# --- I. `tum --profile file` (no command) no longer says "unknown command" ---
out="$(tum --profile "$PROFDIR/prof.util" 2>&1)"; rc=$?
assert_eq "0" "$rc" "I: --profile (no command) exits 0"
assert_not_contains "$out" "unknown command" "I: no unknown-command error"
assert_contains "$out" "no command" "I: prints the no-command hint"

rm -rf "$XDG" "$PROFDIR"
