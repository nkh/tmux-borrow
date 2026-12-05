#!/usr/bin/env bash
# t/steps/46-fixes-round2.sh — regression tests for the round-2 bug fixes.
# Covers: #1 layout-by-path member resolution, #2/#10b completion (files +
# position sides/names + tag in cmds), #3 flip no-slot shows a hidden utility,
# #6 tum ls Type column + cleanup --hidden, #7 tum tag <ref> <newtag> (A3),
# #9/#10a flip hide/show hardening + large hidden session. (#4 popup and #5
# status are covered in 28-popup / 27-status; #8 close-mislabel is a consequence
# of #9's move-rc check, verified by the hide-state assertions here.)
# Run:  make test-46-fixes-round2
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
plan "46 — round-2 fixes (#1,#2,#3,#6,#7,#9,#10)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\n' > "$XDG/tum/logs.util"
tum_ensure_hidden

S="s46$$"
_tm new-session -d -s "$S" -x 120 -y 40
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"

# --- #9: hidden session is large + manual (no collapse) ----------------------
tum_ensure_hidden
sz="$(_tm display-message -p -t "$(tum_hidden_session)" '#{window_width}x#{window_height}' 2>/dev/null)"
W="${sz%x*}"; H="${sz#*x}"
if [[ "$W" -ge 200 && "$H" -ge 100 ]]; then ok "#9: hidden session window is large ($sz)"; else fail "#9: hidden window too small ($sz)"; fi

# --- #1: layout-by-path resolves members beside the layout file --------------
LDIR="$(mktemp -d)"
printf 'layout_id: lp\nfocus: host\nm1: anchor=host, side=right\nm2: anchor=host, side=bottom\n' > "$LDIR/lp.layout"
printf 'command: sleep\nargs: 1000\n' > "$LDIR/m1.util"
printf 'command: sleep\nargs: 2000\n' > "$LDIR/m2.util"
# m1/m2 are NOT in ~/.config/tum — only beside the layout file
if cmd_borrow "$LDIR/lp.layout" >/dev/null 2>&1; then ok "#1: layout-by-path borrowed"; else fail "#1: layout-by-path failed"; fi
mfound=0
while IFS=$'\t' read -r id st; do
  tum_state_managed "$st" || continue
  u="$(tum_state_field "$st" util)"
  [[ "$u" == "m1" || "$u" == "m2" ]] && mfound=$((mfound+1))
done < <(_tm list-panes -a -F "$_TUM_SCAN_FMT")
[[ "$mfound" -eq 2 ]] && ok "#1: both members resolved from beside the layout file" || fail "#1: expected 2 members, found $mfound"
# teardown the layout panes
cmd_close --all --yes >/dev/null 2>&1 || true
rm -rf "$LDIR"

# --- #9/#10a: flip hide/show round-trip; hide actually parks -----------------
export TUM_TARGET_PANE="$hostA"
p="$(cmd_borrow simple)"
cmd_flip >/dev/null
assert_eq "" "$(tum_state_get "$p" host)" "#9: flip hide clears host"
assert_eq "$(tum_hidden_session)" "$(_tm display-message -p -t "$p" '#{session_name}' 2>/dev/null)" "#9: hidden pane is in the hidden session"

# --- #3: flip (no slot) shows a hidden utility when nothing is shown ----------
f="$(cmd_flip 2>&1)"; rc=$?
if [[ "$rc" -eq 0 && "$f" == "$p" ]]; then ok "#3: flip (no slot) shows a hidden utility when nothing shown"; else fail "#3: flip no-slot show-hidden failed (rc=$rc f=$f)"; fi
assert_eq "$hostA" "$(tum_state_get "$p" host)" "#3: pane shown again (host set)"
# nothing shown AND nothing hidden -> non-zero
cmd_close --all --yes >/dev/null 2>&1 || true
rc=0; cmd_flip >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "#3: flip with nothing to flip exits non-zero"; else fail "#3: flip nothing-to-flip should exit non-zero"; fi

# --- #6: tum ls Type column (pool vs owned) + cleanup --hidden ---------------
export TUM_TARGET_PANE="$hostA"
p_simple="$(cmd_borrow simple)"                    # pool (home empty)
lsout="$(cmd_ls)"
assert_contains "$lsout" "Type" "#6: ls shows the Type column header"
assert_contains "$lsout" "pool" "#6: ls shows Type=pool for a borrowed utility"
p_logs="$(cmd_borrow --owned --run logs)"                   # owned (home = hostA)
lsout="$(cmd_ls)"
assert_contains "$lsout" "owned" "#6: ls shows Type=owned for tum borrow --run --owned"
# hide each by focusing on the pane (no-slot flip with >1 shown opens a chooser;
# focusing the borrowed pane itself makes tum_target pick it directly)
export TUM_TARGET_PANE="$p_simple"; cmd_flip >/dev/null   # hide simple
export TUM_TARGET_PANE="$p_logs";    cmd_flip >/dev/null   # hide logs
# MERGE-1: 'tum cleanup' is gone and '--hidden' is gone (use 'tum close' to
# remove hidden utilities). Verify both are rejected.
tum check --hidden >/dev/null 2>&1; rc_h=$?
assert_eq 2 "$rc_h" "#6: tum check --hidden is gone (rc 2)"
tum cleanup >/dev/null 2>&1; rc_c=$?
assert_eq 2 "$rc_c" "#6: tum cleanup is gone (rc 2)"

# --- #7: tum tag <ref> <newtag> tags a hidden utility by name (A3) ------------
export TUM_TARGET_PANE="$hostA"
p7="$(cmd_borrow simple)"                           # shown
cmd_flip >/dev/null                                 # hide it (host="")
out="$(cmd_tag simple z 2>&1)"; rc=$?
if [[ "$rc" -eq 0 && "$out" == "$p7" ]]; then ok "#7: tag <ref> <newtag> tags a hidden utility by name"; else fail "#7: tag by name failed (rc=$rc out=$out)"; fi
assert_eq "z" "$(tum_state_get "$p7" slot)" "#7: slot set to z by name"
rc=0; cmd_tag nosuchutil q >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "#7: tag unknown ref -> non-zero"; else fail "#7: tag unknown ref should error"; fi
cmd_close --all --yes >/dev/null 2>&1 || true

# --- #2/#10b: completion ------------------------------------------------------
# shellcheck disable=SC1091
source "$HERE/../scripts/tum-completion.bash"
COMP_WORDS=(tum t); COMP_CWORD=1; _tum_complete
assert_contains "${COMPREPLY[*]}" "tag" "#2: completion offers 'tag' for 'tum t'"
COMP_WORDS=(tum position "") COMP_CWORD=2; _tum_complete
assert_contains "${COMPREPLY[*]}" "right"  "#10b: position completes sides (right)"
assert_contains "${COMPREPLY[*]}" "bottom" "#10b: position completes sides (bottom)"
COMP_WORDS=(tum position left "") COMP_CWORD=3; _tum_complete
# second arg after position -> utility names (simple, logs are defined)
assert_contains "${COMPREPLY[*]}" "simple" "#10b: position completes utility names (2nd arg)"
COMP_WORDS=(tum -f "") COMP_CWORD=2; _tum_complete
# -f -> file completion (compgen -f yields at least one entry in the repo CWD)
if [[ ${#COMPREPLY[@]} -gt 0 ]]; then ok "#2: -f offers file completion"; else fail "#2: -f should offer files"; fi
COMP_WORDS=(tum borrow exam) COMP_CWORD=2; _tum_complete
assert_contains "${COMPREPLY[*]}" "examples" "#2: borrow completes file paths (examples/) when the token looks like a path"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
