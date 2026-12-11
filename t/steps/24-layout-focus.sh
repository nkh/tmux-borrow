#!/usr/bin/env bash
# t/steps/24-layout-focus.sh — Step 5.4: focus + group flip-flop (N8, N9).
# On borrow, focus the member named by `focus` (or the host, the default — N9).
# Group flip-flop acts on ALL members (N8): group hide hides every member; group
# show shows every member, including any individually-hidden one.
# Run:  make test-24-layout-focus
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

plan "24 — focus + group flip-flop"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/editor.util"
printf 'command: sleep\nargs: 2000\n' > "$XDG/tum/term.util"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/logs.util"
tum_ensure_hidden

active_pane_of_window() {  # <window_id> -> the active pane id of that window
  local win="$1" id
  while IFS= read -r id; do
    [[ "$id" == *1 ]] && { printf '%s\n' "${id%1}"; return 0; }
  done < <(_tm list-panes -t "$win" -F '#{pane_id}#{pane_active}')
  return 1
}
find_member() {  # <win> <util> <gslot> -> pane id
  local win="$1" want="$2" g="$3" id title utilv layv
  while IFS=$'\t' read -r id title; do
    [[ "$title" == tum:* ]] || continue
    utilv="${title#*util=}"; utilv="${utilv%%;*}"
    layv="${title#*layout=}";   layv="${layv%%;*}"
    [[ "$utilv" == "$want" && "$layv" == *:"$g" ]] && { printf '%s\n' "$id"; return 0; }
  done < <(_tm list-panes -t "$win" -F "$_TUM_SCAN_FMT")
  return 1
}

S="s24$$"
_tm new-session -d -s "$S" -x 200 -y 50

# --- Part A: focus = editor leaves editor focused; focus = host leaves host focused
cat > "$XDG/tum/fe.layout" <<'EOF'
layout_id: fe
focus: editor
editor: anchor=host, side=right
term: anchor=host, side=bottom
EOF
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"
g1="$(cmd_borrow fe)"
winA="$(_tm display-message -p -t "$hostA" '#{window_id}')"
edA="$(find_member "$winA" editor "$g1")"
actA="$(active_pane_of_window "$winA")"
assert_eq "$edA" "$actA" "focus: editor -> editor is the active pane"

cat > "$XDG/tum/fh.layout" <<'EOF'
layout_id: fh
focus: host
editor: anchor=host, side=right
term: anchor=host, side=bottom
EOF
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"
export TUM_TARGET_PANE="$hostB"
g2="$(cmd_borrow fh)"
winB="$(_tm display-message -p -t "$hostB" '#{window_id}')"
actB="$(active_pane_of_window "$winB")"
assert_eq "$hostB" "$actB" "focus: host -> host stays the active pane"

# omitting focus defaults to host
cat > "$XDG/tum/fo.layout" <<'EOF'
layout_id: fo
editor: anchor=host, side=right
EOF
hostC="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n c)"
export TUM_TARGET_PANE="$hostC"
g3="$(cmd_borrow fo)"
winC="$(_tm display-message -p -t "$hostC" '#{window_id}')"
actC="$(active_pane_of_window "$winC")"
assert_eq "$hostC" "$actC" "focus omitted -> host is the active pane (default)"

# --- Part B: group flip-flop (N8) -------------------------------------------
cat > "$XDG/tum/grp.layout" <<'EOF'
layout_id: grp
editor: anchor=host, side=right
term: anchor=host, side=bottom
logs: anchor=term, side=bottom
EOF
hostD="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n d)"
export TUM_TARGET_PANE="$hostD"
gg="$(cmd_borrow grp)"
winD="$(_tm display-message -p -t "$hostD" '#{window_id}')"
ed="$(find_member "$winD" editor "$gg")"; tm="$(find_member "$winD" term "$gg")"; lg="$(find_member "$winD" logs "$gg")"
# all three shown initially
for p in "$ed" "$tm" "$lg"; do assert_eq "$hostD" "$(tum_state_get "$p" host)" "$p shown initially"; done

# individually hide one member (editor's own slot)
eslot="$(tum_state_get "$ed" slot)"
cmd_flip "$eslot" >/dev/null
assert_eq "" "$(tum_state_get "$ed" host)" "individual hide: editor hidden"
assert_eq "$hostD" "$(tum_state_get "$tm" host)" "individual hide: term still shown"
assert_eq "$hostD" "$(tum_state_get "$lg" host)" "individual hide: logs still shown"

# group-hide (the group slot): every member hidden (including the shown ones)
cmd_flip "$gg" >/dev/null
for p in "$ed" "$tm" "$lg"; do assert_eq "" "$(tum_state_get "$p" host)" "group hide: $p hidden"; done

# group-show: every member shown again (the individually-hidden editor comes back)
cmd_flip "$gg" >/dev/null
for p in "$ed" "$tm" "$lg"; do assert_eq "$hostD" "$(tum_state_get "$p" host)" "group show: $p shown (editor came back)"; done
# and every member is actually back in the host's window (not stranded in hidden)
winpanes="$(_tm list-panes -t "$winD" -F '#{pane_id}')"
for p in "$ed" "$tm" "$lg"; do assert_contains "$winpanes" "$p" "group show: $p is in the host window"; done

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"