#!/usr/bin/env bash
# t/steps/110-install-list-remove.sh — FEAT-3: tum install/list/remove + the
# data-dir lookup. install copies a .layout/.util into the data dir; list shows
# them; remove deletes by name; tum borrow <name> finds an installed layout via
# the data dir on a clean config (no copy to ~/.config/tum). Runs bash + perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "110 — FEAT-3: tum install / list / remove + data-dir lookup"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
# clean config dir + a private data dir so the lookup is deterministic
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
TDD="$(mktemp -d)"; export TUM_DATA_DIR="$TDD"
IMPL="${TUM_IMPL:-bash}"

# a custom layout + util to install (names NOT in examples/, so the data dir is
# the only place the lookup can find them)
mylayout="$(mktemp -d)/mylayout.layout"
cat > "$mylayout" <<'L'
layout_id: mylayout
editor: anchor=host, side=right, size=30%, command=sleep 3000
L
myutil="$(mktemp -d)/myutil.util"
printf 'command: sleep\nargs: 3000\nslot: 7\n' > "$myutil"

# --- A. install a layout + a util; defs_path finds them via the data dir ---
tum install "$mylayout" >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: A install <layout> exits 0"
assert_eq "$TDD/layouts/mylayout.layout" "$(tum_defs_path mylayout)" "$IMPL: A defs_path finds the installed layout via the data dir"
tum install "$myutil" >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: A install <util> exits 0"
assert_eq "$TDD/utils/myutil.util" "$(tum_defs_path myutil)" "$IMPL: A defs_path finds the installed util via the data dir"

# --- B. --type auto-detected from the extension; --type= override ---
tum install "$mylayout" --type layout >/dev/null 2>&1; assert_eq 0 "$?" "$IMPL: B --type layout accepted"
tum install "$myutil" --type=util >/dev/null 2>&1; assert_eq 0 "$?" "$IMPL: B --type=util accepted"

# --- C. list shows both; --type filters ---
list_all="$(tum list 2>&1)"
assert_contains "$list_all" "mylayout" "$IMPL: C list shows the installed layout"
assert_contains "$list_all" "myutil"   "$IMPL: C list shows the installed util"
list_layouts="$(tum list --type layout 2>&1)"
assert_contains  "$list_layouts" "mylayout" "$IMPL: C list --type layout shows the layout"
assert_not_contains "$list_layouts" "myutil" "$IMPL: C list --type layout excludes utils"

# --- D. remove by name; --type disambiguates a name that is both ---
tum remove myutil >/dev/null 2>&1; assert_eq 0 "$?" "$IMPL: D remove <util> exits 0"
assert_eq "" "$(tum_defs_path myutil 2>/dev/null)" "$IMPL: D the util is gone from defs_path"
# install a layout AND a util with the SAME name -> remove without --type errors
tum install "$mylayout" >/dev/null 2>&1
sameutil="$(mktemp -d)/mylayout.util"; printf 'command: sleep\nargs: 3000\nslot: 8\n' > "$sameutil"
tum install "$sameutil" >/dev/null 2>&1
tum remove mylayout >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "$IMPL: D ambiguous remove (both kinds) errors rc 2 without --type"
tum remove mylayout --type layout >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: D remove --type layout disambiguates"
assert_eq "$TDD/utils/mylayout.util" "$(tum_defs_path mylayout)" "$IMPL: D the util 'mylayout' remains after removing the layout"

# --- E. tum borrow <name> finds an installed layout via the data dir (clean config) ---
S="s110$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
tum install "$mylayout" >/dev/null 2>&1        # reinstall the layout
tum borrow mylayout >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: E tum borrow <installed layout> works via the data dir"
# the layout's member is 'editor' — borrow creates that pane
assert_eq 1 "$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | grep -c editor)" "$IMPL: E the layout's member pane was created"

rm -rf "$XDG" "$TDD" "$(dirname "$mylayout")" "$(dirname "$myutil")" "$(dirname "$sameutil")"
_tm kill-session -t "$S" 2>/dev/null || true
