#!/usr/bin/env bash
# t/steps/71-fixtures-mocks.sh — Step 25 (0.9.0): fixtures, mocks, bash version pin.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "71 — fixtures, mocks, bash version pin"

FX="$HERE/fixtures"

# --- A. fixtures exist and parse cleanly ---
for f in basic.util adhoc.util multi.layout namespaced.layout; do
  [[ -f "$FX/$f" ]] && ok "A: fixture $f exists" || fail "A: fixture $f missing"
done
basic="$(tum_defs_parse "$FX/basic.util" 2>/dev/null)"
assert_contains "$basic" "special command=sleep" "A: basic.util parses (command)"
assert_contains "$basic" "special slot=1" "A: basic.util parses (slot)"
multi="$(tum_defs_parse "$FX/multi.layout" 2>/dev/null)"
assert_contains "$multi" "member editor=" "A: multi.layout parses members"
ns="$(tum_defs_parse "$FX/namespaced.layout" 2>/dev/null)"
assert_contains "$ns" "special layout_id=dev" "A: namespaced.layout has layout_id=dev"

# --- B. a fixture can be borrowed via -f (the on-disk path) ---
S="s71$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
pane="$(cmd_borrow -f "$FX/basic.util" 2>/dev/null)"
assert_match "$pane" '^%[0-9]+$' "B: borrow -f basic.util creates a pane"
assert_eq "basic" "$(tum_state_get "$pane" util)" "B: the pane's util is basic (the fixture filename)"
_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"

# --- C. mock_tmux.bash stubs display-popup (records the call) ---
# re-source bin/tum fresh, then the mock, so the stub takes effect
_TUM_MOCK_TMUX_LOG=()
source "$HERE/lib/mock_tmux.bash"
export TUM_SOCKET="$TUM_TEST_SOCKET"
_tm display-popup -t "test" "hello" 2>/dev/null
assert_eq 1 "${#_TUM_MOCK_TMUX_LOG[@]}" "C: display-popup was recorded by the mock"
assert_contains "${_TUM_MOCK_TMUX_LOG[0]}" "display-popup" "C: mock logged the display-popup call"
# reads still delegate to the real server
out="$(_tm list-panes -a -F '#{pane_id}' 2>/dev/null | head -1)"
[[ -n "$out" ]] && ok "C: read (list-panes) still delegates to the real server" || fail "C: read did not delegate"

# --- D. mock_fzf.bash routes to the numbered-list fallback ---
items="$(mktemp)"; out_f="$(mktemp)"
printf '%s\n' "alpha" "beta" "gamma" > "$items"
source "$HERE/lib/mock_fzf.bash"
pick_out="$(printf '2\n' | tum_picker "pick" "$items" "$out_f" 2>/dev/null; cat "$out_f" 2>/dev/null)"
assert_eq "beta" "$(cat "$out_f")" "D: mock_fzf numbered-list picks the 2nd entry"
rm -f "$items" "$out_f"

# --- E. bin/tum pins bash >= 4 and sources cleanly on bash 4+ ---
assert_match "${BASH_VERSION}" '^([4-9]|[1-9][0-9])\.' "E: the test shell is bash >= 4"
# the guard is present in the file
if grep -q 'BASH_VERSINFO\[0\] < 4' "$HERE/../bin/tum"; then ok "E: bash-4 guard present in bin/tum"; else fail "E: bash-4 guard missing"; fi
# sourcing bin/tum on bash 4+ does not exit
( source "$HERE/../bin/tum" ) 2>/dev/null && ok "E: bin/tum sources cleanly on bash 4+" || fail "E: bin/tum failed to source"
