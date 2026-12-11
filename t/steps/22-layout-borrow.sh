#!/usr/bin/env bash
# t/steps/22-layout-borrow.sh — Step 5.2: borrow a layout (members attach).
# cmd_borrow <layout> resolves all member definitions and inputs before any tmux
# mutation, then adds member panes incrementally beside their anchors at the
# declared side/size. Each member gets its own slot; the group gets a slot
# (encoded in lay as <layout_id>:<group_slot>).
# Run:  make test-22-layout-borrow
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

plan "22 — borrow a layout (members attach)"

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

S="s22$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

gslot="$(cmd_borrow dev)"
assert_match "$gslot" '^[0-9a-z]$' "borrow returns a group slot"

# find the three member panes in the host's window (lay ends with :<gslot>)
win="$(_tm display-message -p -t "$hostA" '#{window_id}')"
find_member() {  # <util-name> -> pane id
  local want="$1" id title utilv layv
  while IFS=$'\t' read -r id title; do
    [[ "$title" == tum:* ]] || continue
    utilv="${title#*util=}"; utilv="${utilv%%;*}"
    layv="${title#*layout=}";   layv="${layv%%;*}"
    [[ "$utilv" == "$want" && "$layv" == *:"$gslot" ]] && { printf '%s\n' "$id"; return 0; }
  done < <(_tm list-panes -t "$win" -F "$_TUM_SCAN_FMT")
  return 1
}
ed="$(find_member editor)"; tm="$(find_member term)"; lg="$(find_member logs)"
[[ -n "$ed" && -n "$tm" && -n "$lg" ]]; if [[ -n "$ed" && -n "$tm" && -n "$lg" ]]; then ok "all three members attached"; else fail "missing members (ed=$ed tm=$tm lg=$lg)"; fi

# each member: lay=dev:<gslot>, host=A, distinct slot
assert_eq "dev:$gslot" "$(tum_state_get "$ed" layout)" "editor lay=dev:<gslot>"
assert_eq "$hostA"      "$(tum_state_get "$ed" host)" "editor host=A"
assert_eq "dev:$gslot" "$(tum_state_get "$tm" layout)" "term lay=dev:<gslot>"
assert_eq "dev:$gslot" "$(tum_state_get "$lg" layout)" "logs lay=dev:<gslot>"
s1="$(tum_state_get "$ed" slot)"; s2="$(tum_state_get "$tm" slot)"; s3="$(tum_state_get "$lg" slot)"
if [[ "$s1" != "$s2" && "$s1" != "$s3" && "$s2" != "$s3" ]]; then ok "members have distinct slots ($s1 $s2 $s3)"; else fail "member slots collide ($s1 $s2 $s3)"; fi
# the group slot is distinct from every member slot
if [[ "$gslot" != "$s1" && "$gslot" != "$s2" && "$gslot" != "$s3" ]]; then ok "group slot distinct from member slots"; else fail "group slot collides with a member slot"; fi

# declared positions: editor right of host, term below host, logs below term
hl="$(_tm display-message -p -t "$hostA" '#{pane_left}')"; ht="$(_tm display-message -p -t "$hostA" '#{pane_top}')"
edl="$(_tm display-message -p -t "$ed" '#{pane_left}')"
tml="$(_tm display-message -p -t "$tm" '#{pane_left}')"; tmt="$(_tm display-message -p -t "$tm" '#{pane_top}')"
lgt="$(_tm display-message -p -t "$lg" '#{pane_top}')"
if [[ "$edl" -gt "$hl" ]]; then ok "editor is to the right of the host"; else fail "editor should be right of host (edl=$edl hl=$hl)"; fi
if [[ "$tmt" -gt "$ht" ]]; then ok "term is below the host"; else fail "term should be below host (tmt=$tmt ht=$ht)"; fi
if [[ "$lgt" -gt "$tmt" ]]; then ok "logs is below term (its anchor)"; else fail "logs should be below term (lgt=$lgt tmt=$tmt)"; fi

# the group slot is itself a free slot nowhere else in the window: flipping it is
# the group toggle (exercised in step 24). Here just confirm it is set on every
# member and stamped as the layout id prefix.
for p in "$ed" "$tm" "$lg"; do
  assert_contains "$(tum_state_get "$p" layout)" "dev:" "member $p lay carries the layout id"
done

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"