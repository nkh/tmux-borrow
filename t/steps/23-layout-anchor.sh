#!/usr/bin/env bash
# t/steps/23-layout-anchor.sh — Step 5.3: member anchoring.
# A member may anchor to another member (not just the host), allowing two panes
# on the same side of the host. editor right of host; logs below editor (its
# anchor), so both sit off the host's right.
# Run:  make test-23-layout-anchor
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

plan "23 — member anchoring (anchor to another member)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/editor.util"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/logs.util"
cat > "$XDG/tum/anch.layout" <<'EOF'
layout_id: anch
editor: anchor=host, side=right, size=60%
logs: anchor=editor, side=bottom, size=30%
EOF
tum_ensure_hidden

S="s23$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

gslot="$(cmd_borrow anch)"

win="$(_tm display-message -p -t "$hostA" '#{window_id}')"
find_member() {
  local want="$1" id title utilv layv
  while IFS=$'\t' read -r id title; do
    [[ "$title" == tum:* ]] || continue
    utilv="${title#*util=}"; utilv="${utilv%%;*}"
    layv="${title#*layout=}";   layv="${layv%%;*}"
    [[ "$utilv" == "$want" && "$layv" == *:"$gslot" ]] && { printf '%s\n' "$id"; return 0; }
  done < <(_tm list-panes -t "$win" -F "$_TUM_SCAN_FMT")
  return 1
}
ed="$(find_member editor)"; lg="$(find_member logs)"
[[ -n "$ed" && -n "$lg" ]] && ok "both members attached" || fail "missing member (ed=$ed lg=$lg)"

assert_eq "anch:$gslot" "$(tum_state_get "$ed" layout)" "editor lay"
assert_eq "anch:$gslot" "$(tum_state_get "$lg" layout)" "logs lay"

# geometry: editor and logs are both to the right of the host; logs is below editor
hl="$(_tm display-message -p -t "$hostA" '#{pane_left}')"
edl="$(_tm display-message -p -t "$ed" '#{pane_left}')"; edt="$(_tm display-message -p -t "$ed" '#{pane_top}')"
lgl="$(_tm display-message -p -t "$lg" '#{pane_left}')"; lgt="$(_tm display-message -p -t "$lg" '#{pane_top}')"
if [[ "$edl" -gt "$hl" ]]; then ok "editor is off the host's right"; else fail "editor should be right of host (edl=$edl hl=$hl)"; fi
if [[ "$lgl" -gt "$hl" ]]; then ok "logs is also off the host's right (anchored to editor)"; else fail "logs should be right of host (lgl=$lgl hl=$hl)"; fi
if [[ "$lgl" -eq "$edl" ]]; then ok "logs shares editor's column (same pane_left)"; else fail "logs should share editor's column (lgl=$lgl edl=$edl)"; fi
if [[ "$lgt" -gt "$edt" ]]; then ok "logs is below editor (its anchor)"; else fail "logs should be below editor (lgt=$lgt edt=$edt)"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"