#!/usr/bin/env bash
# t/steps/76-ls.sh — tum ls: dynamic column widths, terminal-width truncation, --popup.
#
# The old ls used fixed `%-14s %-10s ...` widths, so a long Session value like
# `tum-toggle-<host>` overflowed its 10-wide column and shifted every column
# after it. The new table measures each column's max width and pads with `%-*s`,
# so columns stay aligned. When the total exceeds the terminal width, the widest
# column is shrunk until it fits. `--popup`/`-u` renders the full (untruncated)
# table in a tmux popup (or stdout when headless).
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
plan "76 — tum ls dynamic columns + width + --popup"

S="s76$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/alpha.util"
tum_ensure_hidden

_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
alpha="$(cmd_borrow alpha)"                       # shown, pool, session=tum-hidden
cmd_flip "$(tum_state_get "$alpha" slot)" >/dev/null   # hide alpha (parked in tum-hidden)
tpane="$(cmd_toggle)"                              # adhoc bash, session=tum-toggle-<host> (long name)
tname="tum-toggle-${host#%}"

# --- L1: >1 distinct session -> Session column shown, full name intact -------
out="$(cmd_ls 2>/dev/null)"
assert_contains "$out" "Session" "Session column shown (>1 distinct session)"
assert_contains "$out" "$tname" "ls prints the full toggle session name"

# --- L2: alignment — the toggle row's Layout field sits at the same column as
#       the header's "Layout" (the long session no longer shifts it). The char
#       at the header's Layout column in the toggle row must be '-' (layout). ---
hdr_layout="$(printf '%s\n' "$out" | awk '/^Utility/{ print index($0,"Layout") }')"
trow="$(printf '%s\n' "$out" | grep -- "$tname")"
lay_char="$(printf '%s' "$trow" | awk -v p="$hdr_layout" '{ print substr($0,p,1) }')"
assert_eq "-" "$lay_char" "toggle row's Layout field is at the header's Layout column (aligned)"

# --- L3: --popup falls back to stdout when headless and shows the full table ---
pop="$(cmd_ls --popup 2>/dev/null)"
assert_contains "$pop" "Utility" "--popup output has the header"
assert_contains "$pop" "$tname" "--popup shows the full (untruncated) session name"
assert_contains "$pop" "alpha" "--popup shows hidden alpha too"

# --- L4: terminal-width truncation — with COLUMNS=30 no line exceeds 30 chars -
export COLUMNS=30
narrow="$(cmd_ls 2>/dev/null)"
unset COLUMNS
over="$(printf '%s\n' "$narrow" | awk '{ if (length > 30) c++ } END{ print c+0 }')"
assert_eq "0" "$over" "with COLUMNS=30 no ls line exceeds 30 chars"
