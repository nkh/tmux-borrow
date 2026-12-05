#!/usr/bin/env bash
# t/steps/90-check-size.sh — #29: opt-in destination size check.
# --check-size warns; --check-minimum-size refuses (rc!=0, the just-split pane
# is killed before state is stamped); a .util's `min-size:` opts the utility into
# the check (warn); @tum-min-pane-size is the global default; the default is OFF.
# Runs against both bash and perl (the perl shim overrides cmd_borrow).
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

plan "90 — #29 destination size check (--check-size / --check-minimum-size)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n'               > "$XDG/tum/big.util"     # no min-size
printf 'command: sleep\nargs: 1000\nmin-size: 20\n'  > "$XDG/tum/tall.util"    # declares min 20 rows

# mk_host <tag> — create a fresh 6-row host pane in its own session and pin it as
# TUM_TARGET_PANE. The default side is `right` (a horizontal split), so a borrowed
# pane keeps the full ~6-row height — well under min 20. Each case gets its own
# session so there is no cross-case reuse or pane accumulation.
mk_host() {
  local tag="$1"
  _tm new-session -d -s "s90$tag" -x 100 -y 6
  TUM_TARGET_PANE="$(_tm new-window -P -F '#{pane_id}' -t "s90$tag" -n w)"
}

# T1: default OFF — `big` (no min-size) into a 6-row pane succeeds, no warning.
mk_host t1
out="$(cmd_borrow big --new 2>&1 >/dev/null)"; rc=$?
assert_eq "0" "$rc" "T1: borrow big (no min) succeeds — default off"
assert_not_contains "$out" "too small" "T1: no too-small warning by default"

# T2: `min-size:` declared opts the utility into a WARN — `tall` (min 20) into a
# 6-row pane warns on stderr but still creates the pane (rc 0).
mk_host t2
out="$(cmd_borrow tall --new 2>&1 >/dev/null)"; rc=$?
assert_eq "0" "$rc" "T2: borrow tall (min-size: 20) warns but succeeds"
assert_contains "$out" "too small" "T2: warns 'too small' (min-size: opts in)"

# T3: --check-minimum-size REFUSES — `tall` into a 6-row pane exits non-zero and
# leaves no managed pane in this session (the just-split pane is killed pre-stamp).
mk_host t3
out="$(cmd_borrow tall --new --check-minimum-size 2>&1 >/dev/null)"; rc=$?
if [[ "$rc" -ne 0 ]]; then ok "T3: --check-minimum-size refuses (rc=$rc)"; else fail "T3: --check-minimum-size did not refuse (rc=$rc)"; fi
assert_contains "$out" "too small" "T3: refuses with the too-small message"
n="$(_tm list-panes -t s90t3 -F '#{pane_id}' 2>/dev/null | wc -l | tr -d ' ')"
assert_eq "1" "$n" "T3: refused pane killed — session has only the host pane"

# T4: --check-size + global @tum-min-pane-size warns for a def WITHOUT min-size:.
mk_host t4
_tm set-option -g "@tum-min-pane-size" 20
out="$(cmd_borrow big --new --check-size 2>&1 >/dev/null)"; rc=$?
assert_eq "0" "$rc" "T4: --check-size warns but succeeds"
assert_contains "$out" "too small" "T4: warns via @tum-min-pane-size + --check-size"
_tm set-option -gu "@tum-min-pane-size"

# T5: --check-minimum-size with NO minimum anywhere is a no-op (no false refuse).
mk_host t5
out="$(cmd_borrow big --new --check-minimum-size 2>&1 >/dev/null)"; rc=$?
assert_eq "0" "$rc" "T5: --check-minimum-size with no min is a no-op (succeeds)"
assert_not_contains "$out" "too small" "T5: no warning when no minimum is set"
