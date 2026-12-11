#!/usr/bin/env bash
# t/steps/112-parity.sh — X-1: bash↔perl parity. (1) a static flag-set parity
# check (scripts/parity-check.py) that fails if the two versions drift on which
# flags a command accepts; (2) a few impl-agnostic behavioral assertions that
# run under both TUM_IMPL=bash and TUM_IMPL=perl (so the same scenario must
# pass identically under each).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "112 — X-1: bash/perl parity (flag set + behavior)"
IMPL="${TUM_IMPL:-bash}"

# --- A. static flag-set parity: bash and perl accept the same flags per cmd ---
python3 "$HERE/../scripts/parity-check.py" >/tmp/parity112.out 2>&1; rc=$?
if [[ $rc -eq 0 ]]; then ok "A: parity-check.py: bash and perl agree on flags"; else
  fail "A: parity-check.py reported drift (rc=$rc)"; cat /tmp/parity112.out >&2; fi

# --- B. every command's --help exits 0 under this impl (help is shared) ---
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
cmds="$(tum 2>/dev/null | awk '/^Commands:/{f=1;next} /^$/{f=0} f{print $1}' | tr '\n' ' ')"
# fall back to the registry if the help-index parse is empty
[[ -z "$cmds" ]] && cmds="$(tum_complete_lists 2>/dev/null || true)"
[[ -z "$cmds" ]] && cmds="adopt borrow break check close flip ls pop push restore save select status swap tag toggle install list remove config complete bindings position"
fail_n=0
for c in $cmds; do
  tum "$c" --help >/dev/null 2>&1 || { fail "$IMPL: tum $c --help exits non-zero"; fail_n=$((fail_n+1)); }
done
[[ $fail_n -eq 0 ]] && ok "B: every command's --help exits 0 ($IMPL)"

# --- C. behavioral parity: borrow -> flip -> check(clean) -> ls(lists) -> close ---
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
tum_ensure_hidden
S="s112$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1

p="$(cmd_borrow top)"
assert_match "$p" '^%[0-9]+$' "$IMPL: C borrow returns a pane id"
assert_eq "top" "$(tum_state_get "$p" util)" "$IMPL: C the pane is utility 'top'"
assert_contains "$(_tm list-panes -a -F '#{pane_id}#{@tum-util}')" "top" "$IMPL: C ls sees the borrowed pane"
cmd_flip top >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$p" host)" "$IMPL: C flip hides it (host cleared)"
cmd_check >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "$IMPL: C check exits 0 (no orphans after a clean flip)"
tum close --all --yes >/dev/null 2>&1
assert_eq 0 "$(_tm list-panes -a -F '#{pane_id}#{@tum-util}' | grep -c '^%[0-9]*top$')" "$IMPL: C close --all --yes removed the pane"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
