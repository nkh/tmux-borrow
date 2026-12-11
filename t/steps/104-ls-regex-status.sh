#!/usr/bin/env bash
# t/steps/104-ls-regex-status.sh — COMP-2: `tum ls` regex args, --status, -u removed.
#   - one or more REGEX args filter rows whose Utility OR Layout matches any
#     regex (OR-ed); no regex = the full listing.
#   - --status prints the compact glyph view (parity with perl).
#   - -u is gone (it duplicated -p): `tum ls -u` errors rc 2.
# Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "104 — COMP-2: tum ls regex args + --status + -u removed"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/shell.util"
printf 'command: sleep\nargs: 3000\nslot: 2\n' > "$XDG/tum/logs.util"
printf 'command: sleep\nargs: 3000\nslot: 3\n' > "$XDG/tum/editor.util"
tum_ensure_hidden
S="s104$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"

cmd_borrow shell >/dev/null 2>&1
cmd_borrow logs  >/dev/null 2>&1
cmd_borrow editor >/dev/null 2>&1

ls_utils() { tum ls "$@" | sed 's/  */ /g' | awk 'NR>1{print $1}' | sort; }

# --- A. no regex = full listing (all three) ---
assert_eq "editor logs shell" "$(ls_utils | tr '\n' ' ' | sed 's/ $//')" "$IMPL: A no regex lists every utility"

# --- B. single regex filters by utility name ---
assert_eq "shell" "$(ls_utils '^sh' | tr '\n' ' ' | sed 's/ $//')" "$IMPL: B '^sh' lists only shell"
assert_eq "logs"  "$(ls_utils 'logs$'| tr '\n' ' ' | sed 's/ $//')" "$IMPL: B 'logs$' lists only logs"

# --- C. several regexes are OR-ed ---
assert_eq "editor logs shell" "$(ls_utils '^sh' 'logs$' '^ed' | tr '\n' ' ' | sed 's/ $//')" "$IMPL: C regexes are OR-ed"

# --- D. a regex matching nothing lists nothing (no header noise) ---
assert_eq "" "$(ls_utils 'zzznomatch')" "$IMPL: D a non-matching regex lists nothing"

# --- E. --status: compact glyph view, one line per pane ---
status="$(tum ls --status)"
assert_eq 3 "$(printf '%s\n' "$status" | grep -c .)" "$IMPL: E --status prints one line per pane"
assert_contains "$status" "§ shell"  "$IMPL: E --status shows the shown glyph for shell"
assert_contains "$status" "§ logs"   "$IMPL: E --status shows the shown glyph for logs"

# --- F. -u is removed (unknown option, rc 2) ---
tum ls -u >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "$IMPL: F -u is rejected (rc 2, unknown option)"
err="$(tum ls -u 2>&1)"
assert_contains "$err" "unknown option" "$IMPL: F -u error mentions unknown option"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
