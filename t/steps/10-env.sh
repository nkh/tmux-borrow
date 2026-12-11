#!/usr/bin/env bash
# t/steps/10-env.sh — Step 2.7: environment variables + use-process-env.
# The launched process gets the file's env keys (via split-window -e) on top of
# the inherited environment. Without use-process-env the file value always wins;
# with use-process-env: yes, a key the caller has exported takes the live shell
# value (the file provides defaults). Verified by having the command print $FOO.
# Run:  make test-10-env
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

plan "10 — environment variables + use-process-env"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"

# a util that writes $FOO to the file named by $OUT, then stays alive
write_env_util() {                        # <file> <outpath> [upe]
  local f="$1" out="$2" upe="${3:-}"
  {
    printf "command: sh\n"
    printf "args: -c 'printf %%s \"\$FOO\" > \"\$OUT\"; sleep 1000'\n"
    printf 'FOO: fileval\n'
    printf 'OUT: %s\n' "$out"
    [[ -n "$upe" ]] && printf 'use-process-env: yes\n'
  } > "$f"
}

S="s10$$"
_tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w1)"
export TUM_TARGET_PANE="$host"

# Scenario 1: no use-process-env → file value wins over the caller's export
export FOO=shellval
out1="$(mktemp)"; write_env_util "$XDG/tum/s1.util" "$out1"
p1="$(cmd_borrow s1)"; sleep 0.4
assert_eq "fileval" "$(cat "$out1")" "no use-process-env: file value wins (FOO=fileval)"

# Scenario 2: use-process-env: yes + FOO exported → live shell value wins
out2="$(mktemp)"; write_env_util "$XDG/tum/s2.util" "$out2" yes
p2="$(cmd_borrow s2)"; sleep 0.4
assert_eq "shellval" "$(cat "$out2")" "use-process-env=yes + FOO exported: shell value wins"

# Scenario 3: use-process-env: yes but FOO NOT exported → file value (default)
unset FOO
out3="$(mktemp)"; write_env_util "$XDG/tum/s3.util" "$out3" yes
p3="$(cmd_borrow s3)"; sleep 0.4
assert_eq "fileval" "$(cat "$out3")" "use-process-env=yes + FOO not exported: file value (default)"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG" "$out1" "$out2" "$out3"