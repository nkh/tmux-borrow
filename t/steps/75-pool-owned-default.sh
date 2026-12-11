#!/usr/bin/env bash
# t/steps/75-pool-owned-default.sh — Step 5 (issue 6): pool is the default.
# `tum borrow --new` creates a POOL instance (home empty); `--owned` (on `tum borrow --new` or
# `tum borrow`) binds the instance to the current host (home = host). Nothing is
# owned automatically.
#
# Each part runs on a fresh host window so a prior part's shown instance is not
# re-shown (which would mask the create-time type).
#
# Run:  make test-75-pool-owned-default
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "75 — pool is the default; owned via --owned (issue 6)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/simple.util"
tum_ensure_hidden
S="s75$$"
_tm new-session -d -s "$S" -x 160 -y 40
mk_host() { _tm new-window -P -F '#{pane_id}' -t "$S"; }

# --- A. `tum borrow --new` (no flag) -> POOL (home empty) ---
h="$(mk_host)"; export TUM_TARGET_PANE="$h"
a="$(cmd_borrow --run simple)"
assert_match "$a" '^%[0-9]+$' "A: tum borrow --run creates a pane"
assert_eq "" "$(tum_state_get "$a" home)" "A: tum borrow --run is POOL (home empty)"

# --- B. `tum borrow --run --owned` -> OWNED (home = host) ---
h="$(mk_host)"; export TUM_TARGET_PANE="$h"
b="$(cmd_borrow --owned --run simple)"
assert_match "$b" '^%[0-9]+$' "B: tum borrow --owned --run creates a pane"
assert_eq "$h" "$(tum_state_get "$b" home)" "B: tum borrow --owned --run is OWNED (home=host)"

# --- C. `tum borrow --owned` -> OWNED (home = host) ---
h="$(mk_host)"; export TUM_TARGET_PANE="$h"
c="$(cmd_borrow --owned simple)"
assert_match "$c" '^%[0-9]+$' "C: tum borrow --owned creates a pane"
assert_eq "$h" "$(tum_state_get "$c" home)" "C: tum borrow --owned is OWNED (home=host)"

# --- D. plain `tum borrow` -> POOL (home empty) ---
h="$(mk_host)"; export TUM_TARGET_PANE="$h"
d="$(cmd_borrow simple)"
assert_match "$d" '^%[0-9]+$' "D: tum borrow creates a pane"
assert_eq "" "$(tum_state_get "$d" home)" "D: tum borrow is POOL (home empty)"

# --- E. adhoc: `tum borrow --run --` is pool; `tum borrow --owned --run --` is owned ---
h="$(mk_host)"; export TUM_TARGET_PANE="$h"
e1="$(cmd_borrow --owned -- sleep 3000)"
assert_match "$e1" '^%[0-9]+$' "E: tum borrow --owned -- creates a pane"
assert_eq "$h" "$(tum_state_get "$e1" home)" "E: tum borrow --owned -- is OWNED (home=host)"
h="$(mk_host)"; export TUM_TARGET_PANE="$h"
e2="$(cmd_borrow -- sleep 3000)"
assert_match "$e2" '^%[0-9]+$' "E: tum borrow -- creates a pane"
assert_eq "" "$(tum_state_get "$e2" home)" "E: tum borrow -- is POOL (home empty)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
