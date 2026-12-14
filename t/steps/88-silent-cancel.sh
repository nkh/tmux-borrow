#!/usr/bin/env bash
# t/steps/88-silent-cancel.sh — 0.10.0: picker cancels + no-ops are silent.
#
# The "make the output silent for all the commands" fix removed every
# "tum <cmd>: cancelled" and "tum <cmd>: nothing to X here" message. This is the
# observability test that catches a regression: the moment one of those messages
# is reintroduced, this step fails. No-op cases (no picker invoked) must be
# TRULY silent (empty stderr+stdout); picker-cancel cases must not contain the
# word "cancelled" (the numbered-list menu itself is fine — it is the picker UI,
# not noise).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "88 — silent cancel + no-op (0.10.0)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
# two real utilities so the borrow-chooser has >1 item (perl's tpick fallback
# auto-picks a single item; with 2 it actually prompts, so cancel is exercisable)
printf 'command: sleep\nargs: 300\nslot: 1\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 300\nslot: 2\n' > "$XDG/tum/other.util"
S="s88$$"
_tm new-session -d -s "$S" -x 120 -y 30
h="$(_tm new-window -P -F '#{pane_id}' -t "$S")"
export TUM_TARGET_PANE="$h"

# --- A. no-op cases: no picker is invoked, so output is TRULY empty ----------
# flip with nothing to flip -> rc 1, empty stderr
err="$(cmd_flip 2>&1 >/dev/null </dev/null)"; rc=$?
assert_eq 1 "$rc" "A1: flip nothing-to-flip exits 1"
assert_eq "" "$err" "A1: flip nothing-to-flip is silent (no stderr)"

# close (bare) with nothing to close -> rc 1, empty
err="$(cmd_close 2>&1 >/dev/null </dev/null)"; rc=$?
assert_eq 1 "$rc" "A2: close nothing exits 1"
assert_eq "" "$err" "A2: close nothing is silent"

# close --multi with nothing to close -> rc 1, empty
err="$(cmd_close --multi 2>&1 >/dev/null </dev/null)"; rc=$?
assert_eq 1 "$rc" "A3: close --multi nothing exits 1"
assert_eq "" "$err" "A3: close --multi nothing is silent"

# push with nothing to push -> rc 1, empty
err="$(cmd_push 2>&1 >/dev/null </dev/null)"; rc=$?
assert_eq 1 "$rc" "A4: push nothing exits 1"
assert_eq "" "$err" "A4: push nothing is silent"

# pop with empty stack -> rc 1, empty
err="$(cmd_pop 2>&1 >/dev/null </dev/null)"; rc=$?
assert_eq 1 "$rc" "A5: pop nothing exits 1"
assert_eq "" "$err" "A5: pop nothing is silent"

# break with nothing to break -> rc 1, empty
err="$(cmd_break 2>&1 >/dev/null </dev/null)"; rc=$?
assert_eq 1 "$rc" "A6: break nothing exits 1"
assert_eq "" "$err" "A6: break nothing is silent"

# ls with no managed panes -> rc 0, empty (no "(no managed panes)")
out="$(cmd_ls 2>&1)"; rc=$?
assert_eq 0 "$rc" "A7: empty ls exits 0"
assert_eq "" "$out" "A7: empty ls is silent (no '(no managed panes)')"

# --- B. picker-cancel cases: the menu may print, but "cancelled" must NOT ----
# bindings is read-only (a live stdout list; --popup is a display-popup
# reminder) — it never picks, so there is no "cancel". It always succeeds
# (rc 0), is silent on stderr, and lists what is registered on this server.
"$HERE/../scripts/tum-register-bindings" --defaults >/dev/null 2>&1
err="$(cmd_bindings 2>&1 >/dev/null)"; rc=$?
assert_eq 0 "$rc" "B2: bindings (read-only) exits 0"
assert_eq "" "$err" "B2: bindings is silent on stderr"
out="$(cmd_bindings 2>/dev/null)"
assert_contains "$out" "tum borrow" "B2: bindings lists the borrow binding"

# borrow chooser cancel -> rc 1, no "cancelled" message
err="$(printf '\n' | cmd_borrow 2>&1 >/dev/null)"; rc=$?
assert_eq 1 "$rc" "B3: borrow chooser cancel exits 1"
assert_not_contains "$err" "cancelled" "B3: borrow chooser cancel has no 'cancelled' message"

_tm kill-session -t "$S" 2>/dev/null || true
rm -rf "$XDG"
