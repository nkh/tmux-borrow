#!/usr/bin/env bash
# t/steps/111-borrow-run-fresh.sh — MERGE-3: --fresh/--__fresh removed;
# `--new` stays + `tum borrow --run <name>` are the fresh-named-utility paths (no reuse).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "111 — MERGE-3: --fresh/--__fresh gone; --new + borrow --run <name> = fresh named"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
tum_ensure_hidden
S="s111$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"
count_top() { _tm list-panes -a -F '#{pane_id}#{@tum-util}' | grep -c '^%[0-9]*top$'; }

# --- A. --fresh / --__fresh are gone (rc 2); --new is NOT rejected (it stays, MERGE-3) ---
tum borrow --fresh top    >/dev/null 2>&1; assert_eq 2 "$?" "$IMPL: A --fresh rejected"
tum borrow --__fresh top  >/dev/null 2>&1; assert_eq 2 "$?" "$IMPL: A --__fresh rejected"

# --- B. tum borrow <name> reuses a hidden instance (the only behavior) ---
p1="$(cmd_borrow top)"; tum flip top >/dev/null 2>&1      # create + hide
p2="$(cmd_borrow top)"                                    # re-borrow -> reuses p1
assert_eq "$p1" "$p2" "$IMPL: B borrow <name> reuses the hidden instance"
assert_eq 1 "$(count_top)" "$IMPL: B still one top pane (reused, not duplicated)"

# --- C. tum borrow --run <name> creates a FRESH named instance (no reuse) ---
p3="$(tum borrow --run top)"
assert_match "$p3" '^%[0-9]+$' "$IMPL: C borrow --run <name> returns a pane id"
[[ "$p3" != "$p2" ]] && ok "$IMPL: C borrow --run <name> is a FRESH pane (not reused)" \
                    || fail "$IMPL: C borrow --run <name> reused an instance"
assert_eq 2 "$(count_top)" "$IMPL: C a second top pane was created (fresh, no reuse)"
# the fresh pane is a defined (named) utility, not an adhoc command
assert_eq "defined" "$(tum_state_get "$p3" src)" "$IMPL: C fresh pane src=defined (named utility)"

# --- C2. tum borrow --new <name> creates a FRESH named instance (no reuse) ---
# MERGE-3 reconciliation: --new stays as the canonical "force fresh" borrow flag.
p3b="$(tum borrow --new top)"
assert_match "$p3b" '^%[0-9]+$' "$IMPL: C2 borrow --new <name> returns a pane id"
[[ "$p3b" != "$p3" ]] && ok "$IMPL: C2 --new <name> is a FRESH pane (not reused)" \
                     || fail "$IMPL: C2 --new <name> reused an instance"
assert_eq 3 "$(count_top)" "$IMPL: C2 a third top pane was created (fresh, no reuse)"
assert_eq "defined" "$(tum_state_get "$p3b" src)" "$IMPL: C2 --new pane src=defined (named utility)"
assert_eq "" "$(tum_state_get "$p3b" home)" "$IMPL: C2 --new <name> is a POOL instance (home empty)"

# --- D. --owned --run <name> creates a fresh OWNED named instance ---
p4="$(tum borrow --owned --run top)"
assert_eq "$host" "$(tum_state_get "$p4" home)" "$IMPL: D --owned --run <name> is owned (home=host)"

# --- E. tum borrow -- <cmd> adhoc still works (not a defined utility) ---
p5="$(tum borrow -- sleep 9999)"
assert_match "$p5" '^%[0-9]+$' "$IMPL: E borrow -- <cmd> adhoc still works"
assert_eq "adhoc" "$(tum_state_get "$p5" src)" "$IMPL: E adhoc pane src=adhoc"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
