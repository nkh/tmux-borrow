#!/usr/bin/env bash
# t/steps/21-layout-parse.sh — Step 5.1: layout DSL parser.
# tum_defs_parse on a .layout emits `special layout_id=..` / `special focus=..`
# and `member <name>=anchor=.., side=.., size=..` for every member entry. Helpers
# extract members (in order), per-member anchor/side/size (anchor defaults to
# host), the layout id, and the focus; tum_layout_validate requires a side.
# Run:  make test-21-layout-parse
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

# This step exercises the parser directly (no tmux server), so turn verbose ON
# to make _tum_err emit the validation error the assertions check for.
export _TUM_OPT_VERBOSE=1

plan "21 — layout DSL parser"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
cat > "$XDG/tum/dev.layout" <<'EOF'
layout_id: dev
focus: editor          # editor gets focus when the layout is borrowed
editor: anchor=host, side=right, size=60%
term: anchor=host, side=bottom
logs: anchor=term, side=bottom, size=30%
extra: side=top, size=40%
EOF

parsed="$(tum_defs_parse "$XDG/tum/dev.layout")"

# layout_id + focus come through as special keys
assert_eq "dev"    "$(tum_defs_get layout_id <<<"$parsed")" "layout_id parsed"
assert_eq "editor" "$(tum_defs_get focus <<<"$parsed")"     "focus parsed"

# members, in declaration order
members="$(tum_layout_members <<<"$parsed")"
expected=$'editor\nterm\nlogs\nextra'
assert_eq "$expected" "$members" "members in declaration order"

# per-member anchor/side/size
assert_eq "host" "$(tum_layout_get editor anchor <<<"$parsed")" "editor anchor=host"
assert_eq "right" "$(tum_layout_get editor side <<<"$parsed")"  "editor side=right"
assert_eq "60%" "$(tum_layout_get editor size <<<"$parsed")"    "editor size=60%"

assert_eq "host"   "$(tum_layout_get term anchor <<<"$parsed")" "term anchor=host"
assert_eq "bottom" "$(tum_layout_get term side <<<"$parsed")"   "term side=bottom"
termsize="$(tum_layout_get term size <<<"$parsed" 2>/dev/null || true)"
assert_eq "" "$termsize" "term size omitted (empty)"

assert_eq "term"   "$(tum_layout_get logs anchor <<<"$parsed")" "logs anchor=term (a member)"
assert_eq "bottom" "$(tum_layout_get logs side <<<"$parsed")"   "logs side=bottom"
assert_eq "30%"    "$(tum_layout_get logs size <<<"$parsed")"   "logs size=30%"

# anchor defaults to host when omitted
assert_eq "host" "$(tum_layout_get extra anchor <<<"$parsed")" "extra anchor defaults to host"
assert_eq "top"  "$(tum_layout_get extra side <<<"$parsed")"   "extra side=top"

# tum_layout_id / tum_layout_focus resolve defaults from the file
assert_eq "dev"    "$(tum_layout_id "$XDG/tum/dev.layout")"    "tum_layout_id"
assert_eq "editor" "$(tum_layout_focus "$XDG/tum/dev.layout")" "tum_layout_focus"

# layout_id defaults to the filename when omitted
printf 'focus: host\nm1: side=right\n' > "$XDG/tum/plain.layout"
assert_eq "plain" "$(tum_layout_id "$XDG/tum/plain.layout")" "layout_id defaults to filename"
assert_eq "host"  "$(tum_layout_focus "$XDG/tum/plain.layout")" "focus defaults to host"

# every member here has a side -> validate passes
rc=0; tum_layout_validate <<<"$parsed" || rc=$?
if [[ "$rc" -eq 0 ]]; then ok "validate passes when every member has a side"; else fail "validate should pass for dev.layout"; fi

# side is required: a member with no side fails validate
printf 'm1: anchor=host, size=50%%\n' > "$XDG/tum/bad.layout"
bparsed="$(tum_defs_parse "$XDG/tum/bad.layout")"
errf="$(mktemp)"
rc=0; tum_layout_validate <<<"$bparsed" 2>"$errf" || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "validate fails when a member has no side"; else fail "validate should fail for missing side"; fi
assert_contains "$(cat "$errf")" "missing required side" "validate names the missing side"

rm -rf "$XDG" "$errf"