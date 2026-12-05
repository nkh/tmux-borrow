#!/usr/bin/env bash
# t/steps/94-tag-ambiguous.sh — A3: tum tag <ref> <newtag> with a picker.
# Tags are globally unique; utility names are not. `tum tag <ref> <newtag>`
# finds the pane(s) whose current tag OR utility name matches <ref> (exact).
# A unique match retags directly; a multi-match opens the picker (D2). With no
# stdin the picker cancels, so neither pane is retagged — the "don't silently
# pick the first" guarantee from the old safe-subset test still holds. A
# nonexistent ref errors clearly; a taken newtag is refused (uniqueness).
# Run:  make test-94-tag-ambiguous
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "94 — tum tag <ref> <newtag>: picker on ambiguity, uniqueness enforced (A3)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/unique.util"
tum_ensure_hidden

S="s94$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

# two distinct panes both named "simple" (cmd_borrow --run = borrow --__fresh, no reuse)
p1="$(cmd_borrow --run simple)"
p2="$(cmd_borrow --run simple)"
assert_match "$p1" '^%' "first `tum borrow --run simple` returns a pane id"
assert_match "$p2" '^%' "second `tum borrow --run simple` returns a pane id"
assert_not_contains "$p1" "$p2" "the two simple panes are distinct"

# tagging by the shared name opens a picker; with no stdin it cancels (rc 1),
# and neither pane is retagged — the "don't silently pick the first" guarantee.
err="$(cmd_tag simple mytag </dev/null 2>&1 >/dev/null)"; rc=$?
assert_match "$rc" '^[1-9]' "tum tag <ambiguous-ref> exits non-zero (picker cancelled)"
slot1="$(tum_state_get "$p1" slot 2>/dev/null)"
slot2="$(tum_state_get "$p2" slot 2>/dev/null)"
assert_not_contains "$slot1" "mytag" "p1 slot untouched (not retagged to mytag)"
assert_not_contains "$slot2" "mytag" "p2 slot untouched (not retagged to mytag)"

# a uniquely-named utility tags cleanly: cmd_tag <ref> <newtag>
p3="$(cmd_borrow --run unique)"
out="$(cmd_tag unique mytag 2>/dev/null)"; rc=$?
assert_eq "$rc" "0" "tum tag <unique-ref> <newtag> succeeds"
assert_eq "$(tum_state_get "$p3" slot 2>/dev/null)" "mytag" "unique utility's tag is set to mytag"

# a taken newtag is refused (global uniqueness): mytag is now p3's tag.
# Use --pane-id (via the tum function) to target p1 directly — "simple" is
# ambiguous (two panes) and would open a picker before reaching the uniqueness
# check; --pane-id resolves the target without a picker.
err3="$(tum tag --pane-id "$p1" mytag 2>&1 >/dev/null)"; rc3=$?
assert_match "$rc3" '^[1-9]' "tum tag with a taken newtag exits non-zero"
assert_contains "$err3" "already in use" "taken-newtag error says the tag is in use"

# a ref with no matching pane errors clearly
err2="$(cmd_tag nonexistent mytag </dev/null 2>&1 >/dev/null)"; rc2=$?
assert_match "$rc2" '^[1-9]' "tum tag <unknown-ref> exits non-zero"
assert_contains "$err2" "no pane matches" "unknown-ref error names the problem"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
