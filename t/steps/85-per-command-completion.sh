#!/usr/bin/env bash
# t/steps/85-per-command-completion.sh — issue 14: per-command option completion
# + global options at `tum --<TAB>`.
#
# Run:  make test-85-per-command-completion
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"

plan "85 — per-command completion + global options (issue 14)"

COMP="$HERE/../scripts/tum-completion.bash"

# drive _tum_complete with a fake command line; print COMPREPLY joined by spaces
comp() {  # comp <word>...
  bash -c 'source "'"$COMP"'"; COMP_WORDS=('"$*"'); COMP_CWORD='"$(($#-1))"'; _tum_complete 2>/dev/null; printf "%s " "${COMPREPLY[@]}"'
}

# per-command options
close_opts="$(comp tum close --)"
assert_contains "$close_opts" "--multi"  "close offers --multi"
assert_contains "$close_opts" "--orphans" "close offers --orphans"
assert_contains "$close_opts" "--session" "close offers --session"

config_opts="$(comp tum config --)"
assert_contains "$config_opts" "--schema" "config offers --schema"
assert_contains "$config_opts" "--load"   "config offers --load"

ls_opts="$(comp tum ls --)"
assert_contains "$ls_opts" "--status" "ls offers --status (COMP-2 parity)"
assert_contains "$ls_opts" "--popup"  "ls offers --popup"
assert_not_contains "$ls_opts" " -u "   "ls no longer offers -u (COMP-2 removed)"

save_opts="$(comp tum save -)"
assert_contains "$save_opts" "--json" "save offers --json"
assert_contains "$save_opts" "-j"     "save offers -j"

# global options at `tum --<TAB>`
global_opts="$(comp tum --)"
assert_contains "$global_opts" "--verbose" "tum --<TAB> offers --verbose"
assert_contains "$global_opts" "--json"    "tum --<TAB> offers --json"
assert_contains "$global_opts" "--color"   "tum --<TAB> offers --color"

# config completes config keys (the schema set); help completes commands
config_keys="$(comp tum config "")"
assert_contains "$config_keys" "popup-size"       "config <TAB> offers popup-size"
assert_contains "$config_keys" "default-position" "config <TAB> offers default-position"
help_cmds="$(comp tum help "")"
assert_contains "$help_cmds" "borrow"   "help <TAB> offers borrow"
assert_contains "$help_cmds" "config"   "help <TAB> offers config"

# bindings offers --popup (read-only reminder) + -p
bindings_opts="$(comp tum bindings --)"
assert_contains "$bindings_opts" "--popup" "bindings offers --popup"
assert_contains "$bindings_opts" "-p"      "bindings offers -p"
