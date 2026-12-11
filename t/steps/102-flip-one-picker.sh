#!/usr/bin/env bash
# t/steps/102-flip-one-picker.sh — PICK-4: `tum flip` opens at most ONE picker;
# cancelling it (Esc) stops — no second picker, no pane changed.
#
# Reproduces the double-picker bug: with >=2 utilities shown beside the host,
# `tum flip` used to open a "pick which to hide" picker and, on cancel, fall
# through to a SECOND "pick which hidden to show" picker. A fake tpick counts
# how many times the picker is invoked. Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "102 — PICK-4: one flip = at most one picker; Esc stops"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 3000\nslot: 2\n' > "$XDG/tum/logs.util"
tum_ensure_hidden
S="s102$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
IMPL="${TUM_IMPL:-bash}"

# fake tpick: count invocations; FAKE_MODE=cancel -> no output (Esc),
# FAKE_MODE=pick -> emit the first item's key.
unset TUM_NO_TPICK
fakepick="$(mktemp)"; cat > "$fakepick" <<'FK'
#!/usr/bin/env bash
echo x >> "${PICK_COUNT:?}"
items="${@: -1}"
if [[ "${FAKE_MODE:-cancel}" == "pick" && -f "$items" ]]; then awk -F'\t' 'NR==1{print $1;exit}' "$items"; fi
exit 0
FK
chmod +x "$fakepick"; export TPICK="$fakepick"
PICK_COUNT="$(mktemp)"; export PICK_COUNT

cmd_borrow top >/dev/null 2>&1
cmd_borrow logs >/dev/null 2>&1
_tm select-pane -t "$host" 2>/dev/null        # host focused -> >=2 shown beside it

# managed utilities: shown = "pane+util+hostpane" (e.g. %3top%2), hidden = "pane+util" (no host).
shown_count()  { _tm list-panes -a -F '#{pane_id}#{@tum-util}#{@tum-host}' | grep -cE '^%[0-9]+(top|logs)%[0-9]+$'; }
hidden_count() { _tm list-panes -a -F '#{pane_id}#{@tum-util}#{@tum-host}' | grep -cE '^%[0-9]+(top|logs)$'; }

# --- A. cancel (Esc): exactly one picker, nothing hidden ---
before="$(shown_count)"
: > "$PICK_COUNT"; FAKE_MODE=cancel tum flip >/dev/null 2>&1; rc=$?
calls=$(wc -l < "$PICK_COUNT" | tr -d ' ')
after="$(shown_count)"
assert_eq 1 "$calls"        "$IMPL: cancel fires exactly one picker (not two)"
assert_eq "$before" "$after" "$IMPL: cancel hides nothing (panes unchanged)"
assert_eq 1 "$rc"           "$IMPL: cancel returns rc 1 (no-op)"

# --- B. pick: exactly one picker, the picked pane is hidden ---
: > "$PICK_COUNT"; FAKE_MODE=pick tum flip >/dev/null 2>&1; rc=$?
calls=$(wc -l < "$PICK_COUNT" | tr -d ' ')
assert_eq 1 "$calls"        "$IMPL: pick fires exactly one picker (not two)"
assert_eq 0 "$rc"           "$IMPL: pick returns rc 0 (a pane was flipped)"
# one of the two utilities is now hidden (host field empty)
assert_eq 1 "$(hidden_count)" "$IMPL: pick hid exactly one utility"

rm -rf "$XDG" "$fakepick" "$PICK_COUNT"
_tm kill-session -t "$S" 2>/dev/null || true
