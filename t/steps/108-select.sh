#!/usr/bin/env bash
# t/steps/108-select.sh — FEAT-1: `tum select` switches focus to a managed pane.
#   - tum select <slot> (a number = the tum slot) switches to that pane.
#   - tum select <regex> on utility names: one match selects; several open a
#     picker; none errors.
#   - tum select --picker opens a picker over the current window's panes.
# Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "108 — FEAT-1: tum select (slot | regex | picker)"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 3\n' > "$XDG/tum/editor.util"
printf 'command: sleep\nargs: 3000\nslot: 4\n' > "$XDG/tum/logs.util"
printf 'command: sleep\nargs: 3000\nslot: 5\n' > "$XDG/tum/shell.util"
tum_ensure_hidden
S="s108$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"

cmd_borrow editor >/dev/null 2>&1
cmd_borrow logs    >/dev/null 2>&1
cmd_borrow shell   >/dev/null 2>&1
ed="$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | sed -n 's/^%\([0-9]*\)editor$/\1/p')"; ed="%$ed"
lg="$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | sed -n 's/^%\([0-9]*\)logs$/\1/p')";   lg="%$lg"
sh="$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | sed -n 's/^%\([0-9]*\)shell$/\1/p')";   sh="%$sh"
fw="$(_tm display-message -p -t "$host" '#{window_id}')"
active_of() { _tm display-message -p -t "$fw" '#{pane_id}'; }

# --- A. tum select <slot> (the tum slot, a number) -> that pane ---
tum select 3 >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc"        "$IMPL: A select <slot> exits 0"
assert_eq "$ed" "$(active_of)" "$IMPL: A select 3 focused the editor (slot 3)"

# --- B. tum select <regex> (one match) -> that pane ---
tum select '^logs$' >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc"        "$IMPL: B select <regex> (one match) exits 0"
assert_eq "$lg" "$(active_of)" "$IMPL: B select '^logs$' focused logs"

# --- C. tum select <regex> (several matches) -> the select picker ---
unset TUM_NO_TPICK
fakepick="$(mktemp)"; cat > "$fakepick" <<'FK'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "${PICK_LOG:?}"
items="${@: -1}"
[[ -f "$items" ]] && awk -F'\t' 'NR==1{print $1;exit}' "$items"
exit 0
FK
chmod +x "$fakepick"; export TPICK="$fakepick"
PICK_LOG="$(mktemp)"; export PICK_LOG
: > "$PICK_LOG"; tum select 'l' >/dev/null 2>&1; rc=$?   # 'l' matches logs and shell
assert_eq 0 "$rc" "$IMPL: C select <regex> (several) exits 0 (picker picked)"
assert_contains "$(cat "$PICK_LOG")" "select: pick a pane" "$IMPL: C the select picker opened"
# the picked pane is now the active pane (one of logs/shell)
cur="$(active_of)"
assert_match "$cur" "^($lg|$sh)\$" "$IMPL: C focus moved to one of the matching panes"

# --- D. tum select <regex> (no match) -> error rc 1 ---
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
tum select 'zzznomatch' >/dev/null 2>&1; rc=$?
assert_eq 1 "$rc" "$IMPL: D no match -> error rc 1"

# --- E. tum select --picker -> picker over the current window's panes ---
unset TUM_NO_TPICK
: > "$PICK_LOG"
tum select --picker >/dev/null 2>&1; rc=$?
assert_contains "$(cat "$PICK_LOG")" "select: pick a pane" "$IMPL: E --picker opened the select picker"

rm -rf "$XDG" "$fakepick" "$PICK_LOG"
_tm kill-session -t "$S" 2>/dev/null || true
