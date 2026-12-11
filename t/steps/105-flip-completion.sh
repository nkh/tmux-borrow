#!/usr/bin/env bash
# t/steps/105-flip-completion.sh — COMP-3: `tum flip` completion offers ONLY
# flippable names from the config dir (utility + layout names). No file paths,
# no live state (no group slots, no ns:util pairs, no pane ids). Both the
# generated completion and the generator template agree.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"

plan "105 — COMP-3: tum flip completion — only flippable names"

COMP="$HERE/../scripts/tum-completion.bash"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: x\nslot: 1\n' > "$XDG/tum/shell.util"
printf 'command: x\nslot: 2\n' > "$XDG/tum/logs.util"
cat > "$XDG/tum/dev.layout" <<'L'
layout_id: dev
editor: anchor=host, side=right, command=x
L

# drive _tum_complete with a fake command line; print COMPREPLY joined by spaces
comp() {  # comp <word>...
  bash -c 'source "'"$COMP"'"; COMP_WORDS=('"$*"'); COMP_CWORD='"$(($#-1))"'; _tum_complete 2>/dev/null; printf "%s " "${COMPREPLY[@]}"'
}

# --- A. flip <TAB> offers the utility AND layout names from the config dir ---
reply="$(comp tum flip '')"
assert_contains  "$reply" "shell" "A: flip completion offers the shell utility name"
assert_contains  "$reply" "logs"  "A: flip completion offers the logs utility name"
assert_contains  "$reply" "dev"   "A: flip completion offers the dev layout name"

# --- B. no file paths are offered (a '/' cur yields no path completions) ---
reply="$(comp tum flip '/')"
assert_not_contains "$reply" ".util"   "B: flip completion offers no .util file paths"
assert_not_contains "$reply" ".layout" "B: flip completion offers no .layout file paths"

# --- C. no live state: no pane ids (%N), no group slots, no ns:util pairs ---
reply="$(comp tum flip '')"
assert_not_contains "$reply" "%"      "C: flip completion offers no pane ids (live state)"
assert_not_contains "$reply" ":"      "C: flip completion offers no ns:util or group-slot pairs"
# a prefix narrows to matching names only (still no paths/state)
reply="$(comp tum flip 'sh')"
assert_contains     "$reply" "shell"  "C: prefix 'sh' narrows to shell"
assert_not_contains "$reply" "logs"   "C: prefix 'sh' excludes logs"

# --- D. the generator template agrees with the generated file (flip arm) ---
flip_arm_gen="$(sed -n '/flip|toggle)/,/return 0 ;;/p' "$COMP")"
flip_arm_tpl="$(sed -n '/flip|toggle)/,/return 0 ;;/p' "$HERE/../scripts/gen-completion.sh")"
assert_eq "$flip_arm_tpl" "$flip_arm_gen" "D: generated flip arm matches the template"

rm -rf "$XDG"
