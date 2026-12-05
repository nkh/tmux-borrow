#!/usr/bin/env bash
# t/steps/99-picker-prompts.sh — PICK-1: each picker shows its own verb, and the
# shared "flip/close" string is gone.
#
# A fake tpick records the --prompt value it received to a capture file and
# returns the first candidate key, so we can drive a command to open its picker
# and assert the prompt. flip and tag both resolve through the shared
# tum_target(); if the shared "flip/close" string were still there, both would
# show it. With PICK-1, flip shows "flip: pick a pane" and tag shows
# "tag: pick a pane to retag to '<tag>'". Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "99 — PICK-1: each picker owns its verb (no flip/close)"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 3000\nslot: 2\n' > "$XDG/tum/logs.util"
tum_ensure_hidden
S="s99$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
IMPL="${TUM_IMPL:-bash}"

# fake tpick: record the --prompt value to $PROMPT_CAP; emit the first key from
# the items file (last arg) as the selection.
fakepick="$(mktemp)"; cat > "$fakepick" <<'EOF'
#!/usr/bin/env bash
prev=
items=""
for a in "$@"; do
  if [[ "$prev" == "--prompt" ]]; then printf '%s\n' "$a" >> "${PROMPT_CAP:-/dev/null}"; fi
  prev="$a"; items="$a"
done
if [[ -n "${FAKE_PICK:-}" ]]; then printf '%s\n' "$FAKE_PICK"; exit 0; fi
[[ -f "$items" ]] && awk -F'\t' 'NR==1{print $1; exit}' "$items"
exit 0
EOF
chmod +x "$fakepick"
# Use the fake tpick (opt out of the harness's internal-picker default).
unset TUM_NO_TPICK
export TPICK="$fakepick"

cap="$(mktemp)"   # PROMPT_CAP — one prompt per line

borrow_two() {   # ensure two shown utilities beside the host, host focused
  cmd_borrow top  >/dev/null 2>&1
  cmd_borrow logs >/dev/null 2>&1
  _tm select-pane -t "$host" 2>/dev/null
}

# --- flip: tum_target picker says "flip: pick a pane", never "close" ---
: > "$cap"; export PROMPT_CAP="$cap"
borrow_two
tum flip >/dev/null 2>&1
p="$(cat "$cap")"
assert_contains "$p" "flip: pick a pane" "$IMPL: flip picker prompt is 'flip: pick a pane'"
assert_not_contains "$p" "close" "$IMPL: flip picker has no 'close'"

# --- tag (one-arg): tum_target picker says "tag: pick a pane to retag to '...'" ---
: > "$cap"; export PROMPT_CAP="$cap"
borrow_two
tum tag worktag >/dev/null 2>&1
p="$(cat "$cap")"
assert_contains "$p" "tag: pick a pane to retag to 'worktag'" "$IMPL: tag picker prompt names the tag"
assert_not_contains "$p" "flip/close" "$IMPL: tag picker has no 'flip/close'"

# --- belt-and-suspenders: the shared string is gone from both binaries ---
assert_not_contains "$(cat "$HERE/../bin/tum")"    "flip/close" "$IMPL: bin/tum has no 'flip/close'"
assert_not_contains "$(cat "$HERE/../bin/tum.pl")" "flip/close" "$IMPL: bin/tum.pl has no 'flip/close'"

rm -rf "$XDG" "$fakepick" "$cap"
_tm kill-session -t "$S" 2>/dev/null || true
