#!/usr/bin/env bash
# t/steps/11-argv.sh — Step 2.8: safe argv (rule B tokenization, no eval).
# tum_argv splits args shell-like (whitespace; single/double quotes group and are
# removed; no expansion; no backslash escapes). {{placeholders}} are substituted
# PER-TOKEN after splitting, so a quoted placeholder whose value has spaces stays
# one token. The argv is launched single-quote-escaped, preserving boundaries.
# Verified by a utility that writes its argv (one per line) to a file.
# Run:  make test-11-argv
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
  plan "11 — safe argv (SKIPPED: tprompt absent)"
  skip "tprompt not installed — input declarations require it (D1)"
  exit 0
}

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "11 — safe argv (rule B tokenization + per-token substitution)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
outfile="$(mktemp)"
# the utility runs `printf "%s\n" "$@" > <out>; sleep` so each argv element is a line
cat > "$XDG/tum/argv.util" <<EOF
command: sh
args: -c 'printf "%s\\n" "\$@" > {{out}}; sleep 1000' _ one two 'three four' 'hello {{name}}'
input: name
input: out
slot: a
EOF

S="s11$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$host"

# feed name (with a space) then out, in declaration order
p1="$(printf '%s\n%s\n' "world peace" "$outfile" | cmd_borrow argv 2>/dev/null)"
sleep 0.4
assert_match "$p1" '^%[0-9]+$' "borrow succeeded"

# the outfile should hold exactly: one / two / three four / hello world peace
mapfile -t lines < "$outfile"
assert_eq 4 "${#lines[@]}" "four argv elements written"
assert_eq "one"             "${lines[0]:-}" "token 1: one"
assert_eq "two"             "${lines[1]:-}" "token 2: two"
assert_eq "three four"      "${lines[2]:-}" "token 3: quoted span kept as one token"
assert_eq "hello world peace" "${lines[3]:-}" "token 4: placeholder-with-spaces kept as one token"

# boundary check: 'three four' is ONE arg (not two), so exactly 4 lines not 5
assert_not_contains "$(cat "$outfile")" $'three\nfour' "quoted span did not split on its inner space"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG" "$outfile"