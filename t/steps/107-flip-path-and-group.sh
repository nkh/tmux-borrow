#!/usr/bin/env bash
# t/steps/107-flip-path-and-group.sh — BUG-2: flip accepts file paths and layout
# names; a multi-pane layout flipped without --group opens a picker over EVERY
# pane of that layout.
#   - tum flip ./dev.layout (and /abs, ~/x) borrows the path then flips.
#   - tum flip dev == tum flip dev.layout (name with/without suffix).
#   - tum flip top (utility name) still works.
#   - a multi-pane layout already borrowed, flipped without --group, opens the
#     flip picker listing every pane of that layout (ls rows, PICK-2).
# Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "107 — BUG-2: flip ./path, flip dev == dev.layout, multi-pane picker"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
cat > "$XDG/tum/dev.layout" <<'L'
layout_id: dev
editor: anchor=host, side=right, size=30%, command=sleep 3000
logs: anchor=editor, side=bottom, size=40%, command=sleep 3000
L
printf 'command: sleep\nargs: 3000\nslot: 9\n' > "$XDG/tum/top.util"
tum_ensure_hidden
S="s107$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"
workdir="$XDG/tum"   # cwd with the .layout file for the ./path test

count_panes() { _tm list-panes -a -F '#{pane_id}#{@tum-util}' | grep -cE 'editor|logs'; }
kill_managed() {
  for p in $(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | grep -E '^%[0-9]+.' | sed -E 's/^(%[0-9]+).*/\1/'); do
    _tm kill-pane -t "$p" 2>/dev/null
  done
}

# --- A. tum flip ./dev.layout (relative path) borrows + flips ---
( cd "$workdir" && tum flip ./dev.layout >/dev/null 2>&1 ); rc=$?
assert_eq 0 "$rc"        "$IMPL: A flip ./dev.layout exits 0"
assert_eq 2 "$(count_panes)" "$IMPL: A flip ./dev.layout created both layout panes"
kill_managed

# --- B. tum flip dev (name) == tum flip dev.layout (name with suffix) ---
tum flip dev >/dev/null 2>&1; assert_eq 2 "$(count_panes)" "$IMPL: B flip dev creates both panes"
kill_managed
tum flip dev.layout >/dev/null 2>&1; assert_eq 2 "$(count_panes)" "$IMPL: B flip dev.layout creates both panes (== flip dev)"
kill_managed

# --- C. tum flip top (utility name) still works ---
tum flip top >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: C flip top (utility name) still works"
assert_eq 1 "$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | grep -c top)" "$IMPL: C flip top created the top pane"
kill_managed

# --- D. multi-pane layout already borrowed: flip dev (no --group) -> picker
# with EVERY pane of the layout (no error) ---
cmd_borrow dev >/dev/null 2>&1        # editor + logs shown
unset TUM_NO_TPICK
fakepick="$(mktemp)"; cat > "$fakepick" <<'FK'
#!/usr/bin/env bash
items="${@: -1}"
[[ -f "$items" ]] && cat "$items" >> "${PICK_LOG:?}"
exit 0   # cancel
FK
chmod +x "$fakepick"; export TPICK="$fakepick"
PICK_LOG="$(mktemp)"; export PICK_LOG
: > "$PICK_LOG"
tum flip dev >/dev/null 2>&1; rc=$?
# cancel -> rc 1, but the picker opened (no "use --group" error)
assert_contains "$(cat "$PICK_LOG")" "editor" "$IMPL: D multi-pane picker lists the editor pane"
assert_contains "$(cat "$PICK_LOG")" "logs"   "$IMPL: D multi-pane picker lists the logs pane"
assert_eq 2 "$(grep -cE 'editor|logs' "$PICK_LOG")" "$IMPL: D picker lists every pane of the layout"

rm -rf "$XDG" "$fakepick" "$PICK_LOG"
_tm kill-session -t "$S" 2>/dev/null || true
