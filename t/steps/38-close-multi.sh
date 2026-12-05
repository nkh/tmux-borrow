#!/usr/bin/env bash
# t/steps/38-close-multi.sh — Step C: multi-select kill (tum close --multi/--all).
#
# `tum close --multi` opens tpick (--multi + a pane-capture preview) over
# every managed pane and kills the marked ones. `tum close --all --yes` kills
# every managed pane without a picker. A cancelled --multi kills nothing.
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
plan() { printf '\n== %s ==\n' "$1"; }
plan "38 — multi-select kill (C)"

# a fake tpick that returns the keys in $FAKE_PICK (newline-separated)
fakepick="$(mktemp)"; cat > "$fakepick" <<'EOF'
#!/usr/bin/env bash
[[ -n "${FAKE_PICK:-}" ]] && printf '%s\n' "$FAKE_PICK"
exit 0
EOF
chmod +x "$fakepick"

S="s38$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
p1="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
p2="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
p3="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
tum_state_init "$p1" "a" "$host" "" "1" "" "defined" "" ""
tum_state_init "$p2" "b" "$host" "" "2" "" "defined" "" ""
tum_state_init "$p3" "c" "$host" "" "3" "" "defined" "" ""

# --- C1: --multi marks p1 and p3 -> those killed, p2 remains ------------------
export TPICK="$fakepick"
export FAKE_PICK="$p1"$'\n'"$p3"
out="$(cmd_close --multi 2>/dev/null)"
assert_contains "$out" "closed 2" "C1: --multi killed 2 panes"
remaining="$(_tm list-panes -a -F '#{pane_id}')"
assert_not_contains "$remaining" "$p1" "C1: p1 killed"
assert_not_contains "$remaining" "$p3" "C1: p3 killed"
assert_contains "$remaining" "$p2" "C1: p2 remains"
unset TPICK

# --- C2: --all --yes kills every remaining managed pane -----------------------
out2="$(cmd_close --all --yes 2>/dev/null)"
assert_contains "$out2" "closed" "C2: --all --yes killed"
managed="$(_tm list-panes -a -F '#{?#{@tum-util},tum:managed,}' | grep -c '^tum:managed' || true)"
assert_eq "0" "$managed" "C2: no managed panes remain after --all --yes"

# --- C3: --multi cancelled (empty pick) kills nothing ------------------------
p4="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
tum_state_init "$p4" "d" "$host" "" "4" "" "defined" "" ""
export TPICK="$fakepick"; export FAKE_PICK=""
before="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
rc=0; cmd_close --multi >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "C3: cancelled --multi -> exit 1"
after="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
assert_eq "$before" "$after" "C3: cancelled -> no pane killed"
unset TPICK

_tm kill-session -t "$S" 2>/dev/null || true
rm -f "$fakepick"
