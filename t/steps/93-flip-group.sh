#!/usr/bin/env bash
# t/steps/93-flip-group.sh — issue A2: a bare namespace must not toggle a group.
# `tum flip dev` (a layout namespace) used to flip every pane in the dev group.
# Now it errors with a hint unless --group is given; `tum flip dev --group` flips
# them all. A name multi-match (two panes named the same) still opens the picker.
# Run:  make test-93-flip-group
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

plan "93 — tum flip <namespace> requires --group (A2)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/editor.util"
printf 'command: sleep\nargs: 2000\n' > "$XDG/tum/term.util"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/logs.util"
cat > "$XDG/tum/dev.layout" <<'EOF'
layout_id: dev
editor: anchor=host, side=right, size=60%
term: anchor=host, side=bottom, size=20%
logs: anchor=term, side=bottom, size=30%
EOF
tum_ensure_hidden

S="s93$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

gslot="$(cmd_borrow dev)"
assert_match "$gslot" '^[0-9a-z]$' "borrow dev layout returns a group slot"

# find the three member panes
win="$(_tm display-message -p -t "$hostA" '#{window_id}')"
find_member() {
  local want="$1" id
  while IFS= read -r id; do
    [[ "$(tum_state_get "$id" util 2>/dev/null)" == "$want" ]] && { printf '%s\n' "$id"; return; }
  done < <(_tm list-panes -t "$win" -F '#{pane_id}')
}
ed="$(find_member editor)"; tm="$(find_member term)"; lg="$(find_member logs)"
[[ -n "$ed" && -n "$tm" && -n "$lg" ]] || { echo "93: could not locate members" >&2; exit 1; }

shown() { [[ -n "$(tum_state_get "$1" host 2>/dev/null)" ]]; }   # host set == shown

# all three are shown after borrow (host field non-empty)
assert_match "$(tum_state_get "$ed" host)" '.+' "editor shown after borrow"
assert_match "$(tum_state_get "$tm" host)" '.+' "term shown after borrow"

# `tum flip dev` (bare namespace, no --group) opens a picker over the group's
# panes (BUG-2: was an error mentioning --group); on cancel it flips nothing.
# It must NOT flip the whole group, and must not emit the stale 'use --group' error.
err="$(cmd_flip dev 2>&1 >/dev/null)"; rc=$?
assert_match "$rc" '^[1-9]' "tum flip dev (no --group) exits non-zero (picker cancel)"
assert_not_contains "$err" "use --group" "no stale 'use --group' error (BUG-2: picker instead)"
assert_match "$(tum_state_get "$ed" host)" '.+' "editor still shown after the refused flip"
assert_match "$(tum_state_get "$tm" host)" '.+' "term still shown after the refused flip"
assert_match "$(tum_state_get "$lg" host)" '.+' "logs still shown after the refused flip"

# `tum flip dev --group` hides all three (host field becomes empty)
cmd_flip dev --group >/dev/null
assert_eq "$(tum_state_get "$ed" host)" "" "editor hidden after --group flip"
assert_eq "$(tum_state_get "$tm" host)" "" "term hidden after --group flip"
assert_eq "$(tum_state_get "$lg" host)" "" "logs hidden after --group flip"

# `tum flip dev --group` again shows them all (toggle)
cmd_flip dev --group >/dev/null
assert_match "$(tum_state_get "$ed" host)" '.+' "editor shown after --group toggle back"
assert_match "$(tum_state_get "$tm" host)" '.+' "term shown after --group toggle back"
assert_match "$(tum_state_get "$lg" host)" '.+' "logs shown after --group toggle back"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
