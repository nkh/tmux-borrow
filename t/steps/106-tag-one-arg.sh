#!/usr/bin/env bash
# t/steps/106-tag-one-arg.sh — BUG-1: `tum tag <newtag>` (one arg) resolves its
# target in priority order: focused borrowed pane, then a single hidden reusable
# utility, then a picker over the hidden set, else error. The hidden fallback is
# the piece that was missing. Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "106 — BUG-1: tum tag <newtag> resolves hidden utilities"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/shell.util"
printf 'command: sleep\nargs: 3000\nslot: 2\n' > "$XDG/tum/logs.util"
printf 'command: sleep\nargs: 3000\nslot: 3\n' > "$XDG/tum/edit.util"
tum_ensure_hidden
S="s106$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"

slot_of() { _tm show-options -p -t "$1" -v @tum-slot 2>/dev/null; }

# --- 1. one hidden utility: borrow shell, hide it, tag 'work' (no error) ---
cmd_borrow shell >/dev/null 2>&1
tum flip shell >/dev/null 2>&1        # hide it -> 1 hidden, nothing focused
sh="$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | sed -n 's/^%\([0-9]*\)shell$/\1/p')"
tum tag work >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc"        "$IMPL: B1 one hidden: tum tag exits 0 (no error)"
assert_eq "work" "$(slot_of "%$sh")" "$IMPL: B1 one hidden: the hidden pane is tagged 'work'"

# --- 2. focused borrowed pane is tagged first (regression-safe) ---
cmd_borrow logs >/dev/null 2>&1
lg="$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | sed -n 's/^%\([0-9]*\)logs$/\1/p')"
_tm select-pane -t "%$lg"; export TUM_TARGET_PANE="%$lg"
tum tag dev >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc"        "$IMPL: B2 focused borrowed: tum tag exits 0"
assert_eq "dev" "$(slot_of "%$lg")" "$IMPL: B2 focused borrowed: the focused pane is tagged 'dev'"

# --- 3. several hidden utilities -> the tag picker (no flip/close wording) ---
export TUM_TARGET_PANE="$host"
tum flip logs >/dev/null 2>&1         # hide logs again -> 2 hidden (shell-work, logs-dev)
cmd_borrow edit >/dev/null 2>&1; tum flip edit >/dev/null 2>&1   # 3 hidden now
unset TUM_NO_TPICK
fakepick="$(mktemp)"; cat > "$fakepick" <<'FK'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "${TAG_LOG:?}"
items="${@: -1}"
[[ -f "$items" ]] && head -1 "$items" | awk -F'\t' '{print $1}'
exit 0
FK
chmod +x "$fakepick"; export TPICK="$fakepick"
TAG_LOG="$(mktemp)"; export TAG_LOG
: > "$TAG_LOG"; tum tag prod >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: B3 several hidden: tum tag exits 0 (picker picked one)"
assert_contains "$(cat "$TAG_LOG")" "tag: pick a pane to retag to 'prod'" "$IMPL: B3 the tag picker opened (tag: prompt)"
assert_not_contains "$(cat "$TAG_LOG")" "flip" "$IMPL: B3 no flip/close wording in the tag path"

# --- 4. no candidates (nothing focused, nothing hidden) -> error rc 1 ---
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
# kill every managed pane so nothing is shown OR hidden. (close --all leaves
# hidden panes in bash; kill-pane on managed panes clears them deterministically.)
for p in $(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | grep -E '^%[0-9]+.' | sed -E 's/^(%[0-9]+).*/\1/'); do
  _tm kill-pane -t "$p" 2>/dev/null
done
tum tag orphan >/dev/null 2>&1; rc=$?
assert_eq 1 "$rc" "$IMPL: B4 no candidates: tum tag errors rc 1"

rm -rf "$XDG" "$fakepick" "$TAG_LOG"
_tm kill-session -t "$S" 2>/dev/null || true
