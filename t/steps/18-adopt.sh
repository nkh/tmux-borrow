#!/usr/bin/env bash
# t/steps/18-adopt.sh — Step 4.2: tum adopt (anonymous + named).
# anon: mark the current pane a temporary utility (src=adopted-anon,
# util=adopt-<pane-id>, no file). named: capture command/args/cwd/env from
# /proc/$pid/ and write <name>.util (src=adopted-named).
# Run:  make test-18-adopt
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

plan "18 — tum adopt (anonymous + named)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
S="s18$$"
_tm new-session -d -s "$S" -x 200 -y 50

# --- anon: a pane running sleep -> tum adopt marks it -----------------------
anon="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n anon 'sleep 1000')"
sleep 0.3
export TUM_TARGET_PANE="$anon"
imp="$(cmd_adopt)"
assert_eq "$anon" "$imp" "adopt returns the current pane"
assert_eq "adopted-anon" "$(tum_state_get "$anon" src)" "anon: src=adopted-anon"
assert_eq "adopt-$anon" "$(tum_state_get "$anon" util)" "anon: util=adopt-<pane-id>"
tum_state_has_prefix "$anon"; if [[ $? -eq 0 ]]; then ok "anon: pane is managed (tum: prefix)"; else fail "anon: pane should be managed"; fi

# --- named: a pane running sleep 1000 -> tum adopt editor writes editor.util -
named="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n nm 'sleep 1000')"
sleep 0.3
export TUM_TARGET_PANE="$named"
imp2="$(cmd_adopt editor)"
assert_eq "$named" "$imp2" "named adopt returns the current pane"
assert_eq "adopted-named" "$(tum_state_get "$named" src)" "named: src=adopted-named"
assert_eq "editor" "$(tum_state_get "$named" util)" "named: util=editor"
[[ -f "$XDG/tum/editor.util" ]]; if [[ $? -eq 0 ]]; then ok "named: editor.util written"; else fail "named: editor.util not written"; fi

# the captured definition has command/args/cwd/env
parsed="$(tum_defs_parse "$XDG/tum/editor.util")"
assert_eq "sleep" "$(tum_defs_get command <<<"$parsed")" "named: command captured"
assert_eq "1000"  "$(tum_defs_get args <<<"$parsed")"     "named: args captured"
cwd="$(tum_defs_get cwd <<<"$parsed")"
assert_contains "$cwd" "/" "named: cwd captured (a path)"
# at least one env key captured from /proc/<pid>/environ
envcount="$(tum_defs_count_env <<<"$parsed")"
if [[ "$envcount" -ge 1 ]]; then ok "named: env captured ($envcount keys)"; else fail "named: no env keys captured"; fi

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"