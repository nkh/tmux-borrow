#!/usr/bin/env bash
# scripts/gen-bindings.sh — generate scripts/tum-bindings.conf (the tmux
# bind-key lines) from the keymap definition below.
#
# The keymap is fixed (the tum-root leaves, the tum-layout/go/config sub-tables,
# the tum-flip slot table, the special adopt-named/edit-layout/show-config
# bindings). This script emits the full .conf so `make bindings` regenerates it
# deterministically — edit this script (or scripts/tum-bindings.tsv for the
# popup's pickable list) and re-run, never hand-edit the .conf.
#
# The pickable bindings (the ones `tum bindings` lists / runs) also live in
# scripts/tum-bindings.tsv so the popup and the .conf agree on the leaf set.
#
# Usage: scripts/gen-bindings.sh > scripts/tum-bindings.conf
#        make bindings
set -euo pipefail

# leaf <key> <kind> <command...>  — emit one tum-root leaf binding.
#   kind: popup | shell | special
leaf() {
  local key="$1" kind="$2"; shift 2
  local cmd="$*"
  case "$kind" in
    popup)   printf "bind-key -T tum-root %s display-popup -E -w 80%% -h 80%% 'TUM_IN_POPUP=1 tum %s' \\; switch-client -T root\n" "$key" "$cmd" ;;
    shell)   printf "bind-key -T tum-root %s run-shell -b '%s' \\; switch-client -T root\n" "$key" "$cmd" ;;
    special) printf "bind-key -T tum-root %s display-popup -E '%s' \\; switch-client -T root\n" "$key" "$cmd" ;;
  esac
}
sub() {  # sub <table> <key> <kind> <command>
  local tbl="$1" key="$2" kind="$3" cmd="$4"
  case "$kind" in
    switch)  printf "bind-key -T %s %s switch-client -T %s\n" "$tbl" "$key" "$cmd" ;;
    shell)   printf "bind-key -T %s %s run-shell -b '%s' \\; switch-client -T root\n" "$tbl" "$key" "$cmd" ;;
    special) printf "bind-key -T %s %s display-popup -E '%s' \\; switch-client -T root\n" "$tbl" "$key" "$cmd" ;;
  esac
}

{
cat <<'EOF'
# tmux-borrow key bindings — GENERATED from scripts/gen-bindings.sh by
# `make bindings`. Do not edit by hand; edit gen-bindings.sh (or the TSV for the
# popup's pickable list) and regenerate. Source from your tmux.conf:
#   source-file ~/.config/tmux/tum-bindings.conf
# See man/tum-keymap.5.md for the full scheme. Every binding shells out to the
# same `tum` commands scripts use, so the keymap and the CLI cannot drift apart.
#
# Entry paths:
#   <prefix> H <slot>   -> flip-flop (direct, in the prefix table)
#   <prefix> t <key>    -> the other verbs (the tum-root table)
#   <prefix> t <group> <key> -> a family action

# 1. Flip-flop: bound directly to H in the prefix table, and again under the t
#    leader so it works from either entry path.
bind-key -T prefix H switch-client -T tum-flip
bind-key -T tum-root H switch-client -T tum-flip

# 2. The leader: <prefix> t  ->  enter the tum-root key-table.
bind-key -T prefix t switch-client -T tum-root

# 3. Leaves fire and return to the root table. Interactive bindings (chooser /
#    prompt) run in a display-popup -E so they get a TTY; non-interactive ones
#    use run-shell -b. The display-popup bindings export TUM_IN_POPUP=1 so that,
#    if @tum-popup is on, tum_picker does NOT also pass --popup to tpick —
#    tmux cannot nest popups, and the display-popup already floats the chooser.
EOF
leaf b  popup  borrow
leaf B  popup  borrow --run
leaf x  shell  "tum close"
leaf p  shell  "tum push"
leaf P  shell  "tum pop"
leaf i  shell  "tum adopt"
leaf I  special 'read -p "utility name: " name && tum adopt "$name"'
leaf "?"  special 'tum bindings; printf "\\n-- press any key to dismiss --"; read -rsn1'
leaf Tab shell "tum toggle"
leaf C-r shell "tum position right"
leaf C-l shell "tum position left"
leaf C-t shell "tum position top"
leaf C-b shell "tum position bottom"
leaf k  shell "tum break"
leaf X  shell "tum check --cleanup"

# 4. Flip-flop sub-table: a slot key toggles that slot; Enter is context-aware;
#    q/Esc cancels. One binding per slot key (0-9, a-z).
printf '\nbind-key -T tum-flip Enter run-shell -b '"'"'tum flip'"'"' \\; switch-client -T root\n'
for k in 0 1 2 3 4 5 6 7 8 9 a b c d e f g h i j k l m n o p q r s t u v w x y z; do
  printf "bind-key -T tum-flip %s run-shell -b 'tum flip %s' \\; switch-client -T root\n" "$k" "$k"
done
printf 'bind-key -T tum-flip Escape switch-client -T root\n'

# 5. Group leaders drop into a sub-table for one more key.
printf '\n# 5. Group leaders drop into a sub-table for one more key.\n'
sub tum-root l switch tum-layout
sub tum-root g switch tum-go
sub tum-root c switch tum-config

# 6. Sub-tables: layout, go, config.
printf '\n# 6. Sub-tables: layout, go, config.\n'
sub tum-layout e special 'tum-chooser "Edit layout" <(ls ~/.config/tum/*.layout) /tmp/tum.out && ${EDITOR:-vi} ~/.config/tum/$(basename "$(cat /tmp/tum.out)")'
sub tum-layout l shell 'ls ~/.config/tum/*.layout'
sub tum-layout q switch root
sub tum-layout Escape switch root
printf '\n'
sub tum-go l shell 'tum ls'
sub tum-go c shell 'tum check'
sub tum-go s shell 'tum status'
sub tum-go q switch root
sub tum-go Escape switch root
printf '\n'
sub tum-config e shell '${EDITOR:-vi} ~/.config/tum/'
sub tum-config s shell 'tmux show-options -g | command grep "@tum"'
sub tum-config q switch root
sub tum-config Escape switch root

# 7. Cancel from the leader.
printf '\n# 7. Cancel from the leader.\n'
sub tum-root q switch root
sub tum-root Escape switch root

# 8. Bindings menu: <prefix> B -> a popup of every binding; pick one to run it.
printf '\n# 8. Bindings menu: <prefix> B -> a popup of every binding; pick one to run it.\n'
printf "bind-key -T prefix B run-shell -b 'tum bindings'\n"
}
