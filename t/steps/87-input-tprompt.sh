#!/usr/bin/env bash
# t/steps/87-input-tprompt.sh — issues 1/2: `input:` declarations carry
# default=/choices=; tum shells out to tprompt (hard dep). Non-tty with a
# default uses it; stdin answers are read; no default + no answer errors.
#
# Run:  make test-87-input-tprompt
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "87 — input: default=/choices= + tprompt shell-out (issues 1/2)"

command -v tprompt >/dev/null 2>&1 || { echo "tprompt not installed — skipping" >&2; exit 0; }

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
tum_ensure_hidden
S="s87$$"; _tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S")"; export TUM_TARGET_PANE="$host"

# --- A. default= is used non-tty (no prompt, no stdin answers needed) ---
# With stdin not a tty, tum tees it (here: /dev/null = empty) into an answers
# file and passes --answers-from; an empty answers file means "use defaults",
# so create succeeds without any stdin. (The {{mode}} substitution itself is
# verified by 09-input.)
cat > "$XDG/tum/probe.util" <<EOF
command: sleep
args: 1000
cwd: /tmp
input: mode default=auto choices=always,auto,never
slot: 1
EOF
pa="$(cmd_borrow probe </dev/null 2>/dev/null)"
assert_match "$pa" '^%[0-9]+$' "A: default= used non-tty (create succeeded, no stdin)"
_tm kill-pane -t "$pa" 2>/dev/null || true

# --- B. stdin answers are read (positional tprompt reads one line per input) ---
cat > "$XDG/tum/who.util" <<EOF
command: sleep
args: 1000
cwd: /tmp
input: who
slot: 2
EOF
pb="$(printf 'me\n' | cmd_borrow who 2>/dev/null)"
assert_match "$pb" '^%[0-9]+$' "B: stdin answer read (create succeeded)"
_tm kill-pane -t "$pb" 2>/dev/null || true

# --- C. no default + no answer (non-tty) -> tprompt errors, create fails ---
cat > "$XDG/tum/bare.util" <<EOF
command: sleep
args: 1000 {{x}}
cwd: /tmp
input: x
slot: 3
EOF
rc=0; err="$(cmd_borrow bare </dev/null 2>&1 >/dev/null)" || rc=$?
assert_eq 1 "$rc" "C: no default + no answer fails non-zero"
assert_contains "$err" "x" "C: error names the missing input 'x'"
# tprompt runs with --error-message, so the reason must be tprompt's own —
# and because this is an interactive-request failure it reaches stderr even
# with verbosity OFF (not gated behind -v). Re-run with @tum-verbose off to
# pin that: a user at a terminal must never see a silent failure here.
_tm set-option -g -u @tum-verbose 2>/dev/null || true
rc=0; err="$(cmd_borrow bare </dev/null 2>&1 >/dev/null)" || rc=$?
assert_eq 1 "$rc" "C: silent mode still fails non-zero"
assert_contains "$err" "required field 'x' is empty" "C: tprompt's --error-message text reaches stderr with verbose OFF"
tum_t set-option -g @tum-verbose on 2>/dev/null || true

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
