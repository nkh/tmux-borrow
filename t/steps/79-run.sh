#!/usr/bin/env bash
# t/steps/79-run.sh — `tum borrow -- <cmd...>` (adhoc always-create).
#
# `tum run` is removed; `tum borrow --`/`--run` is the replacement. The adhoc
# path calls adhoc_create directly (no reuse), so a second call gets its own
# slot via the fixed tum_slot_for. No command after -- -> exit 2.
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
plan "79 — tum borrow -- (adhoc always-create; replaces tum run)"

S="s79$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- R1: tum borrow -- <cmd> creates a pool adhoc pane ---
pane="$(cmd_borrow -- sleep 2000)"
assert_match "$pane" '^%[0-9]+$' "tum borrow -- returns a pane id"
assert_eq "sleep" "$(tum_state_get "$pane" util)" "tum borrow -- util = command basename"
assert_eq ""      "$(tum_state_get "$pane" home)" "tum borrow -- is pool (home empty)"
assert_eq "$host" "$(tum_state_get "$pane" host)" "tum borrow -- host bound"
assert_eq "adhoc" "$(tum_state_get "$pane" src)"  "tum borrow -- src=adhoc"

# --- R2: tum borrow -- with no command -> exit 2 ---
rc=0; err="$(cmd_borrow -- 2>&1 >/dev/null)" || rc=$?
assert_eq 2 "$rc" "tum borrow -- (no command) -> exit 2"
assert_contains "$err" "command" "tum borrow -- error mentions a command is needed"

# --- R3: `tum run` is gone (no command launcher); adhoc is `tum borrow --`/`--run` ---
res="$(_tum_cmd_resolve ru)"
assert_eq "NONE" "$res" "ru does NOT resolve (tum run removed; no launcher)"

# --- R4: two `tum borrow --` get distinct slots (the slot fix) ---
p1="$(cmd_borrow -- sleep 3000)"
p2="$(cmd_borrow -- sleep 3000)"
s1="$(tum_state_get "$p1" slot)"
s2="$(tum_state_get "$p2" slot)"
assert_match "$p1" '^%[0-9]+$' "first tum borrow -- created a pane"
assert_match "$p2" '^%[0-9]+$' "second tum borrow -- created a pane"
[[ -n "$s1" && -n "$s2" && "$s1" != "$s2" ]] \
  && ok "two tum borrow -- got distinct slots ($s1 vs $s2)" \
  || fail "two tum borrow -- shared a slot ($s1 / $s2)"

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
