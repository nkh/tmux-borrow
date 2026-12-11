#!/usr/bin/env bash
# t/steps/98-silent-actions.sh — SILENT-1: action commands are silent on a
# terminal unless -v/--verbose (or @tum-verbose). Verifies close / cleanup /
# config-set / save-window / adopt print nothing without verbose and print
# their confirmation with -v. Runs against both bash and perl: the perl shim
# (sourced when TUM_IMPL=perl) redirects cmd_* to bin/tum.pl, and `tum -v`
# hands _TUM_OPT_VERBOSE to perl via env (perl-shim.sh).
#
# The "silent on a terminal" branch cannot run in the harness (no tty), so this
# step turns @tum-verbose OFF and asserts empty output for the no-verbose call,
# then uses `tum -v` for the narration call — the same contract a real terminal
# sees (silent unless -v).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "98 — SILENT-1: actions silent unless -v"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
# The harness turns @tum-verbose ON; turn it OFF so the no-verbose calls really
# are silent (a per-call -v still overrides, via the dispatcher).
tum_t set-option -g @tum-verbose off

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
tum_ensure_hidden
S="s98$$"
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host" TUM_NO_TPICK=1
IMPL="${TUM_IMPL:-bash}"

# --- close: silent without -v; "closed N pane(s)" with -v ---
cmd_borrow top >/dev/null 2>&1
out="$(tum close --all --yes 2>&1)"
assert_eq "" "$out" "$IMPL: close silent without -v"
cmd_borrow top >/dev/null 2>&1
outv="$(tum -v close --all --yes 2>&1)"
assert_contains "$outv" "closed 1 pane" "$IMPL: close prints 'closed 1 pane' with -v"

# --- check --cleanup: silent without -v; "reaped N pane(s)" with -v (MERGE-1) ---
# nothing to reap -> silent unless -v.
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w2)"; export TUM_TARGET_PANE="$host"
out="$(tum check --cleanup 2>&1)"
assert_eq "" "$out" "$IMPL: check --cleanup silent without -v (nothing to reap)"
outv="$(tum -v check --cleanup 2>&1)"
assert_contains "$outv" "reaped" "$IMPL: check --cleanup prints with -v"

# --- config set: silent without -v; "tum config: @tum-<k>=<v>" with -v ---
out="$(tum config popup-size 90x80 2>&1)"
assert_eq "" "$out" "$IMPL: config set silent without -v"
outv="$(tum -v config popup-size 90x80 2>&1)"
assert_contains "$outv" "@tum-popup-size=90x80" "$IMPL: config set prints with -v"

# --- save --window -o: silent without -v; "saved window ... -> file" with -v ---
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w3)"; export TUM_TARGET_PANE="$host"
cmd_borrow top >/dev/null 2>&1
snap="$(mktemp)"
out="$(tum save --window -o "$snap" 2>&1)"
assert_eq "" "$out" "$IMPL: save --window -o silent without -v"
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w4)"; export TUM_TARGET_PANE="$host"
cmd_borrow top >/dev/null 2>&1
outv="$(tum -v save --window -o "$snap" 2>&1)"
assert_contains "$outv" "saved window" "$IMPL: save --window -o prints with -v"

# --- adopt --others: silent without -v; "adopted N pane(s)" with -v ---
# A window with the host + one unmanaged split pane: `adopt --others` adopts it.
# mk_adopt_window sets $host and TUM_TARGET_PANE in the CURRENT shell (not a
# subshell) so adopt --others targets this window.
mk_adopt_window() {
  host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n wa)"
  _tm split-window -h -d -t "$host" 2>/dev/null
  export TUM_TARGET_PANE="$host"
}
mk_adopt_window
out="$(tum adopt --others 2>&1)"
# adopt prints the group slot via _tum_result (the result id, like borrow); the
# "adopted N pane(s)" confirmation is what SILENT-1 gates, so assert it is absent.
assert_not_contains "$out" "adopted" "$IMPL: adopt --others confirmation silent without -v"
mk_adopt_window
outv="$(tum -v adopt --others 2>&1)"
assert_contains "$outv" "adopted" "$IMPL: adopt --others prints with -v"

# restore harness default for any later step sharing this server
tum_t set-option -g @tum-verbose on 2>/dev/null || true
rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
