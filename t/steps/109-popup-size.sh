#!/usr/bin/env bash
# t/steps/109-popup-size.sh — FEAT-2: --popup-size per-command + config default;
# cells (100x40) and percent (80%x60%) both accepted.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "109 — FEAT-2: --popup-size (cells + percent; per-command + config)"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
tum_ensure_hidden
S="s109$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"

# _tum_popup_size is a bash helper sourced from bin/tum (the perl shim sources
# bin/tum too), so it reads @tum-popup-size from tmux for both impls.

# --- A. default is 80%x60% (percent) ---
unset _TUM_OPT_POPUP_SIZE TUM_POPUP_SIZE
_tm set-option -g -u @tum-popup-size 2>/dev/null || true
assert_eq "80%x60%" "$(_tum_popup_size)" "$IMPL: A default popup size is 80%x60%"

# --- B. cells (100x40) and percent (80%x60%) both pass through verbatim ---
_TUM_OPT_POPUP_SIZE=100x40;  assert_eq "100x40"  "$(_tum_popup_size)" "$IMPL: B cells size 100x40 passes through"
_TUM_OPT_POPUP_SIZE=80%x60%; assert_eq "80%x60%" "$(_tum_popup_size)" "$IMPL: B percent size 80%x60% passes through"
unset _TUM_OPT_POPUP_SIZE

# --- C. tum config popup-size sets the persistent default (cells + percent) ---
tum config popup-size 100x40 >/dev/null 2>&1
assert_eq "100x40" "$(_tum_popup_size)" "$IMPL: C 'tum config popup-size 100x40' sets the default"
tum config popup-size 80%x60% >/dev/null 2>&1
assert_eq "80%x60%" "$(_tum_popup_size)" "$IMPL: C 'tum config popup-size 80%x60%' (percent) sets the default"
_tm set-option -g -u @tum-popup-size 2>/dev/null || true

# --- D. per-command --popup-size is accepted on a popup-bearing command ---
cmd_borrow top >/dev/null 2>&1
tum ls --popup-size 120x50 >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: D 'tum ls --popup-size 120x50' is accepted (rc 0)"
tum ls --popup-size 80%x60% >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: D 'tum ls --popup-size 80%x60%' is accepted (rc 0)"
# bash: the per-command flag re-injects into the global for that run
if [[ "$IMPL" == bash ]]; then
  tum close --popup-size 120x50 >/dev/null 2>&1
  assert_eq "120x50" "${_TUM_OPT_POPUP_SIZE:-}" "bash: D per-command --popup-size re-injects into _TUM_OPT_POPUP_SIZE"
fi

# --- E. --popup-size with no value errors rc 2 ---
tum ls --popup-size >/dev/null 2>&1; rc=$?
assert_eq 2 "$rc" "$IMPL: E --popup-size with no value errors rc 2"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
