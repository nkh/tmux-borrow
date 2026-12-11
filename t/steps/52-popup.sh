#!/usr/bin/env bash
# t/steps/52-popup.sh — Step 6 (0.9.0): fzf popup always-on.
# Verifies the popup decision: popup is ON by default (no $TMUX check), forced
# inline by --no-popup / TUM_NO_POPUP / the TUM_IN_POPUP nested guard, and the
# popup size comes from --popup-size / TUM_POPUP_SIZE. No tmux needed for the
# decision helpers; the numbered-menu fallback is exercised against the server.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "52 — popup always-on (no \$TMUX check, nested guard, size)"

# --- A. popup is ON by default (no $TMUX required) ---
_tum_reset_globals
unset TUM_NO_POPUP TUM_IN_POPUP TUM_POPUP_SIZE
if _tum_use_popup; then ok "A: popup on by default (no \$TMUX check)"; else fail "A: popup should be on by default"; fi

# --- B. --no-popup forces inline ---
_tum_reset_globals; _TUM_OPT_NO_POPUP=1
if ! _tum_use_popup; then ok "B: --no-popup forces inline"; else fail "B: --no-popup should force inline"; fi

# --- C. TUM_NO_POPUP=1 forces inline ---
_tum_reset_globals; TUM_NO_POPUP=1
if ! _tum_use_popup; then ok "C: TUM_NO_POPUP=1 forces inline"; else fail "C: TUM_NO_POPUP should force inline"; fi

# --- D. TUM_IN_POPUP nested guard forces inline ---
_tum_reset_globals; TUM_IN_POPUP=1
if ! _tum_use_popup; then ok "D: TUM_IN_POPUP forces inline (no nesting)"; else fail "D: TUM_IN_POPUP should force inline"; fi

# --- E. popup size from --popup-size ---
_tum_reset_globals; _TUM_OPT_POPUP_SIZE="90x80"
assert_eq "90x80" "$(_tum_popup_size)" "E: --popup-size honored"

# --- F. popup size from TUM_POPUP_SIZE env ---
_tum_reset_globals; unset _TUM_OPT_POPUP_SIZE; TUM_POPUP_SIZE="70x50"
assert_eq "70x50" "$(_tum_popup_size)" "F: TUM_POPUP_SIZE honored"

# --- G. --popup-size wins over TUM_POPUP_SIZE ---
_tum_reset_globals; _TUM_OPT_POPUP_SIZE="99x99"; TUM_POPUP_SIZE="70x50"
assert_eq "99x99" "$(_tum_popup_size)" "G: --popup-size wins over env"

# --- H. no size set -> default 80%x60% (FEAT-2: percent default; was 80x60) ---
_tum_reset_globals; unset TUM_POPUP_SIZE
assert_eq "80%x60%" "$(_tum_popup_size)" "H: default 80%x60% when unset"

# --- I. numbered-menu fallback when no picker is available (against the server) ---
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
S="s52$$"
_tm new-session -d -s "$S" -x 100 -y 30
# tpick is the selection tool. If NOT configured, tum uses its internal
# numbered-list fallback. If configured but the binary is missing, tum ERRORS.
items="$(mktemp)"; out="$(mktemp)"
printf '%s\n' "alpha" "beta" "gamma" > "$items"
# I1: no tpick configured -> internal numbered-list fallback; "2" picks beta
unset TPICK; _tm set-option -gu @tum-picker 2>/dev/null || true
TUM_NO_POPUP=1 pick_out="$(printf '2\n' | TUM_NO_POPUP=1 tum_picker "test" "$items" "$out" 2>/dev/null; cat "$out" 2>/dev/null)"
assert_eq "beta" "$(cat "$out")" "I1: numbered-menu fallback picks the 2nd entry"
# I2: tpick set to a missing binary -> ERROR (no silent fallback), exit non-zero
: > "$out"
TPICK=/nonexistent-tum rc=0; TPICK=/nonexistent-tum tum_picker "test" "$items" "$out" >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "I2: tpick set-but-not-found errors (exit $rc)"; else fail "I2: tpick set-but-not-found should error"; fi
assert_eq "" "$(cat "$out")" "I2: nothing written on the error"
rm -f "$items" "$out"
_tm kill-session -t "$S" 2>/dev/null || true
