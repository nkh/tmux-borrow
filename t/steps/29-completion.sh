#!/usr/bin/env bash
# t/steps/29-completion.sh — Step 7.1: bash completion (scripts/tum-completion.bash).
# `complete -p tum` shows a completion is registered; `tum bor<TAB>` -> borrow;
# `tum borrow sim<TAB>` -> simple (utility/layout names from the defs dir).
# Run:  make test-29-completion
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"

plan "29 — bash completion"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\n' > "$XDG/tum/logs.util"

# shellcheck disable=SC1091
source "$HERE/../scripts/tum-completion.bash"

# a completion is registered for tum
comp="$(complete -p tum 2>/dev/null)"
if [[ -n "$comp" ]]; then ok "complete -p tum shows a registered completion"; else fail "no completion registered for tum"; fi
assert_contains "$comp" "_tum_complete" "the registered completion is _tum_complete"

# tum bor<TAB> -> borrow
COMP_WORDS=(tum bor); COMP_CWORD=1; COMPREPLY=()
_tum_complete
assert_contains "${COMPREPLY[*]}" "borrow" "tum bor<TAB> completes to borrow"

# tum <prefix> narrows to the matching commands
COMP_WORDS=(tum p); COMP_CWORD=1; COMPREPLY=()
_tum_complete
assert_contains "${COMPREPLY[*]}" "pop"   "tum p<TAB> includes pop"
assert_contains "${COMPREPLY[*]}" "push"  "tum p<TAB> includes push"

# tum borrow sim<TAB> -> simple (utility names from the defs dir)
COMP_WORDS=(tum borrow sim); COMP_CWORD=2; COMPREPLY=()
_tum_complete
assert_contains "${COMPREPLY[*]}" "simple" "tum borrow sim<TAB> completes to simple"

# tum borrow <TAB> lists every utility/layout name
COMP_WORDS=(tum borrow ""); COMP_CWORD=2; COMPREPLY=()
_tum_complete
assert_contains "${COMPREPLY[*]}" "simple" "tum borrow <TAB> lists simple"
assert_contains "${COMPREPLY[*]}" "logs"   "tum borrow <TAB> lists logs"

# a non-matching prefix yields no completions
COMP_WORDS=(tum zzzz); COMP_CWORD=1; COMPREPLY=()
_tum_complete
if [[ -z "${COMPREPLY[*]}" ]]; then ok "tum zzzz<TAB> yields no completions"; else fail "tum zzzz<TAB> should yield nothing (got ${COMPREPLY[*]})"; fi

rm -rf "$XDG"