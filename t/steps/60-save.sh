#!/usr/bin/env bash
# t/steps/60-save.sh — Step 14 (0.9.0): tum save (layout-format + --json).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "60 — tum save (layout-format + --json + -o)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
S="s60$$"
_tm new-session -d -s "$S" -x 140 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
p_top="$(cmd_borrow top)";   tum_state_set "$p_top" layout "dev:"
p_logs="$(cmd_borrow logs)"

# --- A. save is registered in the trie ---
assert_eq "OK save" "$(_tum_cmd_resolve save)" "A: save resolves in the trie"

# --- B. default layout-format output: one block per session, member lines ---
out="$(cmd_save 2>/dev/null)"
assert_contains "$out" "# session:" "B: layout output has a session block"
assert_contains "$out" "top: anchor=" "B: top member line present"
assert_contains "$out" "logs: anchor=" "B: logs member line present"
assert_contains "$out" "pane=$p_top" "B: pane id recorded"
assert_contains "$out" "command=" "B: command recorded"

# --- C. -o writes to a file ---
tmp="$(mktemp)"
cmd_save -o "$tmp" 2>/dev/null
[[ -s "$tmp" ]] && ok "C: -o wrote a non-empty file" || fail "C: -o wrote nothing"
assert_contains "$(cat "$tmp")" "top: anchor=" "C: file has the layout content"
rm -f "$tmp"

# --- D. --json output is valid JSON (validated with jq when available) ---
json="$(cmd_save --json 2>/dev/null)"
assert_contains "$json" '"util":"top"' "D: json has top record"
assert_contains "$json" '"util":"logs"' "D: json has logs record"
assert_contains "$json" '"namespace":"dev"' "D: json has the dev namespace"
assert_contains "$json" '"visible":true' "D: json has visible field"
if command -v jq >/dev/null 2>&1; then
  cnt="$(printf '%s' "$json" | jq 'length')"
  assert_eq 2 "$cnt" "D: jq counts 2 records"
  ut="$(printf '%s' "$json" | jq -r '.[0].util')"
  assert_match "$ut" '^(top|logs)$' "D: jq reads the util field"
else
  ok "D: jq not installed; skipping jq validation"
fi

# --- E. --json -o writes JSON to a file ---
jtmp="$(mktemp)"
cmd_save --json -o "$jtmp" 2>/dev/null
assert_contains "$(cat "$jtmp")" '"util":"top"' "E: json file has top record"
rm -f "$jtmp"

# --- F. a hidden pane is recorded with visible:false ---
cmd_flip top >/dev/null 2>&1
json2="$(cmd_save --json 2>/dev/null)"
# top is now hidden -> one record has visible:false
if printf '%s' "$json2" | grep -q '"util":"top","namespace":"dev"[^}]*"visible":false' 2>/dev/null \
  || printf '%s' "$json2" | grep -q '"visible":false'; then
  ok "F: hidden pane recorded as visible:false"
else
  fail "F: hidden pane not marked visible:false"
fi

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
