#!/usr/bin/env bash
# t/steps/12-validate.sh — Step 2.9: command validation.
# Before borrow, tum_validate checks the command exists and is executable (PATH
# lookup or absolute path) and that every env key is a valid variable name; a
# failure names the offending command/key, exits non-zero, and creates no pane.
# R2: a valid-name typo becomes an env var (accepted); only an invalid name errors.
# Run:  make test-12-validate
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

plan "12 — command validation"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"

S="s12$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$host"

managed_count() { _tm list-panes -a -F "$_TUM_SCAN_FMT" | awk -F'\t' '$2 ~ /^tum:/ {c++} END{print c+0}'; }

# --- a bad command fails, names the command, creates no pane -----------------
printf 'command: nonexistent-tool-xyz\nslot: 1\n' > "$XDG/tum/bad.util"
before="$(managed_count)"
rc=0; err="$(cmd_borrow bad </dev/null 2>&1 >/dev/null)" || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "bad command fails non-zero"; else fail "bad command should fail"; fi
assert_contains "$err" "nonexistent-tool-xyz" "error names the command"
after="$(managed_count)"
assert_eq "$before" "$after" "no pane created for a bad command"

# --- a valid command succeeds ------------------------------------------------
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/good.util"
p="$(cmd_borrow good </dev/null 2>/dev/null)"
sleep 0.3
assert_match "$p" '^%[0-9]+$' "valid command succeeds"
assert_eq "sleep" "$(_tm display-message -p -t "$p" '#{pane_current_command}')" "running sleep"

# --- an invalid env key (not a variable name) is a parse error ----------------
printf 'command: sleep\nargs: 1000\nFOO-BAR: oops\nslot: 1\n' > "$XDG/tum/badenv.util"
before="$(managed_count)"
rc=0; err="$(cmd_borrow badenv </dev/null 2>&1 >/dev/null)" || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "invalid env key fails non-zero"; else fail "invalid env key should fail"; fi
assert_contains "$err" "FOO-BAR" "error names the invalid key"
after="$(managed_count)"
assert_eq "$before" "$after" "no pane created for an invalid env key"

# --- R2: a valid-name env key (even a likely typo) is accepted ----------------
printf 'command: sleep\nargs: 1000\nPAGER: less\nslot: 1\n' > "$XDG/tum/validenv.util"
p2="$(cmd_borrow validenv </dev/null 2>/dev/null)"
assert_match "$p2" '^%[0-9]+$' "valid-name env key accepted (R2)"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"