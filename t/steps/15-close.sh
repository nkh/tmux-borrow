#!/usr/bin/env bash
# t/steps/15-close.sh — Step 3.3: tum close (multi-picker kill).
# Bare `tum close` is equivalent to `tum close --multi`: it opens the picker
# over every managed pane (shown, hidden, orphan) and kills the marked ones.
# `tum close --all --yes` kills every managed pane without prompting. State
# dies with the pane; survivors keep their state. With no tpick/fzf the picker
# falls back to the numbered tum-chooser (one pick per invocation).
# Run:  make test-15-close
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

plan "15 — tum close (multi-picker kill; bare == --multi)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\nslot: 2\n' > "$XDG/tum/logs.util"
tum_ensure_hidden

S="s15$$"
_tm new-session -d -s "$S" -x 200 -y 50
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"

all_panes() { _tm list-panes -a -F '#{pane_id}'; }
managed_left() {
  local id st found=""
  while IFS=$'\t' read -r id st; do tum_state_managed "$st" && found="$found$ id"; done < <(_tm list-panes -a -F "$_TUM_SCAN_FMT")
  printf '%s' "$found"
}

# --- scenario 1: bare `tum close` opens the picker and kills the marked pane --
export TUM_TARGET_PANE="$hostA"
p1="$(cmd_borrow simple)"
out="$(printf '1\n' | cmd_close 2>/dev/null)"        # picker lists p1; pick #1
assert_contains "$out"       "closed" "bare close reports a kill count"
assert_not_contains "$(all_panes)" "$p1" "bare close killed the marked pane"

# --- scenario 2: bare `tum close` and `tum close -m` are the same shape -------
export TUM_TARGET_PANE="$hostA"
p2="$(cmd_borrow logs)"
bare="$(printf '1\n' | cmd_close      2>/dev/null)"
export TUM_TARGET_PANE="$hostA"
p2b="$(cmd_borrow logs)"
mult="$(printf '1\n' | cmd_close -m   2>/dev/null)"
assert_contains "$bare" "closed" "bare close kills via the picker"
assert_contains "$mult" "closed" "--multi close kills via the picker"
assert_not_contains "$(all_panes)" "$p2"  "bare close killed p2"
assert_not_contains "$(all_panes)" "$p2b" "--multi close killed p2b"

# --- scenario 3: `tum close --all --yes` kills every managed pane -------------
export TUM_TARGET_PANE="$hostA"
cmd_borrow simple >/dev/null
cmd_borrow logs   >/dev/null
out="$(cmd_close --all --yes 2>/dev/null)"
assert_contains "$out" "closed" "--all --yes reports a kill count"
assert_eq "" "$(managed_left)" "--all --yes left no managed panes"

# --- scenario 4: nothing to close -> non-zero --------------------------------
export TUM_TARGET_PANE="$hostA"
rc=0; cmd_close >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "nothing to close exits non-zero"; else fail "nothing-to-close should exit non-zero"; fi

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG"
