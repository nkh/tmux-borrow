#!/usr/bin/env bash
# t/steps/54-namespace-match.sh — Step 8 (0.9.0): layout:utility namespace matching.
# Verifies _tum_name_matches (pure) and _tum_target_resolve (integration): a token
# matches a pane's full name if the token-glob matches the full name OR any
# ':'-split part. `top` matches dev:top and debug:top; `dev:t` matches dev:top
# but NOT debug:top.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "54 — namespace + picker matching (layout:utility, glob on :-split)"

# --- A. bare token matches the util part across namespaces ---
if _tum_name_matches top top;         then ok "A: top matches top";         else fail "A: top should match top"; fi
if _tum_name_matches top dev:top;     then ok "A: top matches dev:top";     else fail "A: top should match dev:top"; fi
if _tum_name_matches top debug:top;   then ok "A: top matches debug:top";   else fail "A: top should match debug:top"; fi
if _tum_name_matches top dev:topping; then ok "A: top matches dev:topping"; else fail "A: top should match dev:topping"; fi

# --- B. ns:prefix matches only within that namespace ---
if _tum_name_matches dev:t dev:top;   then ok "B: dev:t matches dev:top";   else fail "B: dev:t should match dev:top"; fi
if _tum_name_matches dev:t dev:tail;  then ok "B: dev:t matches dev:tail";  else fail "B: dev:t should match dev:tail"; fi
if ! _tum_name_matches dev:t debug:top; then ok "B: dev:t does NOT match debug:top"; else fail "B: dev:t should NOT match debug:top"; fi

# --- C. explicit glob chars are honored (no trailing * implied) ---
if _tum_name_matches 'top*' top;      then ok "C: top* matches top";        else fail "C: top* should match top"; fi
if _tum_name_matches 'top*' topping;  then ok "C: top* matches topping";    else fail "C: top* should match topping"; fi
# bare `top` is treated as `top*` (per spec), so it DOES match topping
if _tum_name_matches 'top' topping;   then ok "C: bare top matches topping (trailing * implied)"; else fail "C: bare top should match topping"; fi

# --- D. ? and [] glob chars ---
if _tum_name_matches 't?p' top;       then ok "D: t?p matches top";         else fail "D: t?p should match top"; fi
if _tum_name_matches 't[oa]p' top;    then ok "D: t[oa]p matches top";      else fail "D: t[oa]p should match top"; fi
if _tum_name_matches 't[oa]p' tap;    then ok "D: t[oa]p matches tap";      else fail "D: t[oa]p should match tap"; fi
if ! _tum_name_matches 't[oa]p' tip;  then ok "D: t[oa]p does NOT match tip"; else fail "D: t[oa]p should NOT match tip"; fi

# --- E. no match ---
if ! _tum_name_matches zzz dev:top;   then ok "E: zzz does not match";      else fail "E: zzz should not match"; fi
if ! _tum_name_matches dev:zzz dev:top; then ok "E: dev:zzz does not match dev:top"; else fail "E: dev:zzz should not match"; fi

# --- F. integration: _tum_target_resolve finds a namespaced pane ---
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
S="s54$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/tail.util"
_tm new-session -d -s "$S" -x 120 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# borrow top, then stamp it into the dev namespace
p_top="$(cmd_borrow top)"
tum_state_set "$p_top" layout "dev:"

# _tum_target_resolve 'dev:top' -> unique match
got="$(_tum_target_resolve dev:top 2>/dev/null)"
assert_eq "$p_top" "$got" "F: resolve dev:top -> the dev-namespaced pane"

# _tum_target_resolve 'dev:t' -> also matches dev:top (prefix)
got2="$(_tum_target_resolve dev:t 2>/dev/null)"
assert_eq "$p_top" "$got2" "F: resolve dev:t -> dev:top (prefix match)"

# borrow tail into dev too, then dev:t is ambiguous (dev:top + dev:tail)
p_tail="$(cmd_borrow tail)"
tum_state_set "$p_tail" layout "dev:"
_tum_target_resolve dev:t 2>/dev/null; rc=$?
assert_eq 2 "$rc" "F: dev:t ambiguous after adding dev:tail"

# debug:top does NOT resolve dev:top
got3="$(_tum_target_resolve debug:top 2>/dev/null)"; rc3=$?
assert_eq 1 "$rc3" "F: debug:top does NOT match dev:top"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
