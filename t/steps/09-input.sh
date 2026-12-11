#!/usr/bin/env bash
# t/steps/09-input.sh — Step 2.6: input prompting + {{placeholder}} substitution.
# At create time, tum prompts for every declared input (in declaration order)
# BEFORE any tmux mutation, then substitutes the answers into args, cwd, and
# command (env values are static, never substituted). Reuse never prompts. A
# non-interactive create (empty stdin) fails naming the missing inputs.
# Run:  make test-09-input
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

# D1: this test needs tprompt (external) for `input:` declarations. Skip
# cleanly when it is absent instead of failing the whole step.
command -v tprompt >/dev/null 2>&1 || {
  plan "09 — input prompting (SKIPPED: tprompt absent)"
  skip "tprompt not installed — input declarations require it (D1)"
  exit 0
}

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "09 — input prompting + placeholder substitution"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
TMP="$(mktemp -d)"; logfile="$TMP/system.log"; printf 'a log line\n' > "$logfile"
# inputs declared dir then file (the order answers must be fed)
cat > "$XDG/tum/log-tail.util" <<EOF
command: tail
args: -n 200 -f {{file}}
cwd: {{dir}}
input: dir
input: file
slot: l
EOF
tum_ensure_hidden

S="s09$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$host"

# create with stdin fed (dir, then file — declaration order)
errf="$(mktemp)"
p1="$(printf '%s\n%s\n' "$TMP" "$logfile" | cmd_borrow --run log-tail 2>"$errf")"
sleep 0.3
assert_match "$p1" '^%[0-9]+$' "create succeeded with inputs"
assert_eq "tail" "$(_tm display-message -p -t "$p1" '#{pane_current_command}')" "running tail"
pid="$(_tm display-message -p -t "$p1" '#{pane_pid}')"
cmdline="$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)"
assert_contains "$cmdline" "$logfile" "args substituted with the file path"
assert_contains "$cmdline" "-n 200" "args: -n 200 preserved"
assert_contains "$cmdline" "-f" "args: -f preserved"
assert_eq "$TMP" "$(_tm display-message -p -t "$p1" '#{pane_current_path}')" "cwd substituted with dir"

# reuse does NOT prompt: hide, then borrow with empty stdin — no prompt, same pane
_tm_move "$p1" "$(tum_hidden_session):"; tum_state_set "$p1" host ""
errf2="$(mktemp)"
p2="$(cmd_borrow log-tail </dev/null 2>"$errf2")"
assert_eq "$p1" "$p2" "reuse brings the same instance"
assert_not_contains "$(cat "$errf2")" "dir:" "reuse did not prompt for dir"
assert_not_contains "$(cat "$errf2")" "file:" "reuse did not prompt for file"
# hide it again so it doesn't interfere below
_tm_move "$p2" "$(tum_hidden_session):"; tum_state_set "$p2" host ""

# non-interactive create (empty stdin) → fails naming the missing inputs
rc=0; err="$(cmd_borrow --run log-tail </dev/null 2>&1 >/dev/null)" || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "non-interactive create fails non-zero"; else fail "non-interactive create should fail"; fi
assert_contains "$err" "input" "error mentions input (tprompt reports the missing one)"
assert_contains "$err" "dir"  "error names the missing input 'dir'"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG" "$TMP" "$errf" "$errf2"
