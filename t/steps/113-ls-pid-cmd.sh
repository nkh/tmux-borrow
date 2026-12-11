#!/usr/bin/env bash
# t/steps/113-ls-pid-cmd.sh — 0.11: `tum ls` shows the Pid column (always) and,
# with --full, a Command column: the running command + args from /proc/<pid>/cmdline.
# Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"

plan "113 — tum ls Pid column + --full Command"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/probe.util"
tum_ensure_hidden
S="s113$$"
_tm new-session -d -s "$S" -x 200 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
IMPL="${TUM_IMPL:-bash}"

probe_pane="$(cmd_borrow probe 2>/dev/null)"
tmux_pid="$(_tm display-message -p -t "$probe_pane" '#{pane_pid}' 2>/dev/null)"

# --- A. Pid column is always shown (between Pane and State) ---
out="$(tum ls 2>/dev/null)"
assert_contains "$out" "Pid" "$IMPL: A Pid header is present by default"
row="$(printf '%s\n' "$out" | grep '^probe ')"
assert_contains "$row" "shown" "$IMPL: A probe row is present and shown"
# Pane id (%N) immediately followed by the process pid (a number)
assert_match "$row" '%[0-9]+ +[0-9]+' "$IMPL: A Pane id is followed by the Pid (a number)"
assert_contains "$row" "$tmux_pid" "$IMPL: A the Pid column matches tmux's #{pane_pid}"

# --- B. --full adds the Command column (command + args) ---
full="$(tum ls --full 2>/dev/null)"
assert_contains "$full" "Command" "$IMPL: B --full adds the Command header"
frow="$(printf '%s\n' "$full" | grep '^probe ')"
assert_contains "$frow" "sleep 1000" "$IMPL: B Command column shows the running argv (sleep 1000)"

# --- C. --full is accepted (rc 0); an unknown option still errors (rc 2) ---
tum ls --full >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: C --full exits 0"
tum ls --bogus >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "$IMPL: C unknown ls option still errors (rc 2)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
