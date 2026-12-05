#!/usr/bin/env bash
# t/steps/36-adhoc.sh — Step D: adhoc utilities (tum borrow --new/borrow -- <cmd>).
#
# `tum borrow -- <cmd...>` and `tum borrow -- <cmd...>` run a one-off command as a
# managed pane with no .util file (src=adhoc). The utility name is the command's
# basename. `new --` is owned (home=host); `borrow --` is pool (home empty). The
# argv is passed verbatim; a hidden adhoc can be re-borrowed by name.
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
plan "36 — adhoc utilities (D)"

S="s36$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- D1: tum borrow --owned -- <cmd> creates an owned adhoc pane (issue 6: bare
# `new --` is pool; `--owned` makes it owned) -------------------------------
pane="$(cmd_borrow --owned -- sleep 1000)"
assert_match "$pane" '^%[0-9]+$' "adhoc new returns a pane id"
assert_eq "sleep"  "$(tum_state_get "$pane" util)" "adhoc util = command basename"
assert_eq "$host"  "$(tum_state_get "$pane" home)" "adhoc new is owned (home=host)"
assert_eq "$host"  "$(tum_state_get "$pane" host)" "adhoc new host bound"
assert_eq "adhoc"  "$(tum_state_get "$pane" src)"  "adhoc src=adhoc"
sleep 0.2
assert_eq "sleep" "$(_tm display-message -p -t "$pane" '#{pane_current_command}')" "adhoc pane runs the command"

# -- with no command -> usage error (exit 2)
rc=0; cmd_borrow -- >/dev/null 2>&1 || rc=$?
assert_eq 2 "$rc" "tum borrow -- (no command) -> exit 2"

# --- D2: tum borrow -- <cmd> creates a pool adhoc; bad commands error ---------
bpane="$(cmd_borrow -- sleep 2000)"
assert_eq "sleep" "$(tum_state_get "$bpane" util)" "borrow -- adhoc util name"
assert_eq ""      "$(tum_state_get "$bpane" home)" "borrow -- adhoc is pool (home empty)"
assert_eq "$host" "$(tum_state_get "$bpane" host)" "borrow -- adhoc host bound"
assert_eq "adhoc" "$(tum_state_get "$bpane" src)"  "borrow -- adhoc src=adhoc"

# a command that does not exist -> error, no pane created
before="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
rc=0; cmd_borrow -- no-such-command-12345 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "bad adhoc command -> non-zero exit"; else fail "bad adhoc command should error"; fi
after="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
assert_eq "$before" "$after" "bad adhoc command creates no pane"

# tum borrow -- with no command -> exit 2
rc=0; cmd_borrow -- >/dev/null 2>&1 || rc=$?
assert_eq 2 "$rc" "tum borrow -- (no command) -> exit 2"

# --- D3: multi-token argv verbatim; path basename; tum ls lists adhoc --------
apane="$(cmd_borrow -- bash -c 'echo MARKER_ADX; sleep 30')"
assert_eq "bash" "$(tum_state_get "$apane" util)" "multi-token adhoc util = command basename"
sleep 0.4
assert_contains "$(_tm capture-pane -p -t "$apane" 2>/dev/null)" "MARKER_ADX" "multi-token command ran verbatim (MARKER_ADX printed)"
# a command given by absolute path -> util name is its basename
sleep_bin="$(command -v sleep)"
ppane="$(cmd_borrow -- "$sleep_bin" 7000)"
assert_eq "sleep" "$(tum_state_get "$ppane" util)" "path command -> util = basename"
ls_out="$(cmd_ls)"
assert_contains "$ls_out" "bash" "tum ls lists the adhoc bash pane"
assert_contains "$ls_out" "sleep" "tum ls lists the adhoc sleep panes"

_tm kill-session -t "$S" 2>/dev/null || true

# --- D4: a hidden adhoc is re-borrowable by name; no per-cwd dedup -----------
XDG4="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG4"   # no defs -> borrow <name> resolves adhoc
S4="s36d4$$"
_tm new-session -d -s "$S4" -x 120 -y 30
h4="$(_tm new-window -P -F '#{pane_id}' -t "$S4" -n w)"
export TUM_TARGET_PANE="$h4"
owned="$(cmd_borrow --owned -- sleep 5000)"            # owned adhoc, home=h4, util=sleep
assert_eq "$h4" "$(tum_state_get "$owned" home)" "D4: owned adhoc home=h4"
cmd_flip >/dev/null                          # hide it (context-aware via tum_target)
assert_eq "" "$(tum_state_get "$owned" host)" "D4: owned adhoc hidden"
reused="$(cmd_borrow sleep)"                 # no def -> resolve reuses the hidden adhoc
assert_eq "$owned" "$reused" "D4: borrow <name> reuses the hidden adhoc"
second="$(cmd_borrow -- sleep 6000)"         # a fresh adhoc (no dedup)
if [[ "$second" != "$owned" && -n "$second" ]]; then ok "D4: borrow -- creates a second adhoc (no dedup)"; else fail "D4: second adhoc should be a new pane"; fi
rm -rf "$XDG4"
_tm kill-session -t "$S4" 2>/dev/null || true
