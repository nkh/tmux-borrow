#!/usr/bin/env bash
# t/steps/103-flip-borrowed-pane.sh — PICK-5: the four-point flip contract.
#   1. tum flip INSIDE a borrowed pane hides that utility and leaves the host
#      window's active pane on the host (the host shell is untouched).
#   2. the flip picker lists every flippable utility, INCLUDING the one just hid.
#   3. Esc in the picker is a strict no-op (nothing hidden/restored/moved).
#   4. a pane flipped back by a real action returns to its original position.
# Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "103 — PICK-5: flip inside a borrowed pane (4-point contract)"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
cat > "$XDG/tum/dev.layout" <<'L'
layout_id: dev
editor: anchor=host, side=right, size=30%, command=sleep 3000
L
printf 'command: sleep\nargs: 3000\nslot: 5\n' > "$XDG/tum/top.util"
tum_ensure_hidden
S="s103$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"

cmd_borrow dev >/dev/null 2>&1
cmd_borrow top >/dev/null 2>&1
ed="$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | sed -n 's/^%\([0-9]*\)editor$/\1/p')"; ed="%$ed"
fw="$(_tm display-message -p -t "$host" '#{window_id}')"
geom0="$(_tm display-message -p -t "$ed" '#{pane_width}x#{pane_height}')"

# --- 1. flip inside the borrowed editor: hide it, host window active = host ---
_tm select-pane -t "$ed"; export TUM_TARGET_PANE="$ed"
tum flip >/dev/null 2>&1
assert_eq ""     "$(_tm show-options -p -t "$ed" -v @tum-host 2>/dev/null)" "$IMPL: P1 borrowed pane hidden (host cleared)"
assert_eq "$host" "$(_tm display-message -p -t "$fw" '#{pane_id}')"        "$IMPL: P1 host window active pane is the host"

# hide the other utility too, so 0 are shown and >=2 are hidden -> the no-arg
# flip opens the hidden picker (the one the contract is about).
export TUM_TARGET_PANE="$host"
tum flip top >/dev/null 2>&1

# --- 2 + 3. hidden picker lists the just-hid pane; Esc is a strict no-op ---
unset TUM_NO_TPICK
fakepick="$(mktemp)"; cat > "$fakepick" <<'FK'
#!/usr/bin/env bash
items="${@: -1}"
[[ -f "$items" ]] && cat "$items" >> "${ITEMS_LOG:?}"
[[ -n "${FAKE_PICK:-}" ]] && printf '%s\n' "$FAKE_PICK"
exit 0
FK
chmod +x "$fakepick"; export TPICK="$fakepick"
ITEMS_LOG="$(mktemp)"; export ITEMS_LOG
snap() { _tm list-panes -a -F '#{pane_id}#{@tum-util}#{@tum-host}' | sort; }
before="$(snap)"
: > "$ITEMS_LOG"; FAKE_PICK="" tum flip >/dev/null 2>&1
assert_contains "$(cat "$ITEMS_LOG")" "editor" "$IMPL: P2 hidden picker lists the just-flipped pane (editor)"
assert_eq "$before" "$(snap)"        "$IMPL: P3 Esc is a strict no-op (panes unchanged)"

# --- 4. pick the hidden editor back: it returns at its original position ---
: > "$ITEMS_LOG"; FAKE_PICK="$ed" tum flip >/dev/null 2>&1
assert_eq "$host" "$(_tm show-options -p -t "$ed" -v @tum-host 2>/dev/null)" "$IMPL: P4 picked pane shown again (host set)"
assert_eq "$geom0" "$(_tm display-message -p -t "$ed" '#{pane_width}x#{pane_height}')" "$IMPL: P4 pane returns to original geometry"

rm -rf "$XDG" "$fakepick" "$ITEMS_LOG"
_tm kill-session -t "$S" 2>/dev/null || true
