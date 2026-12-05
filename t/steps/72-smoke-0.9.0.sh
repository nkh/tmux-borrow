#!/usr/bin/env bash
# t/steps/72-smoke-0.9.0.sh — Step 27 (0.9.0): final end-to-end smoke.
# Walks a representative flow through the new dispatcher, state model, parking
# lot, namespaces, and the new commands, then asserts the version.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "72 — 0.9.0 end-to-end smoke"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\nslot: 2\n' > "$XDG/tum/logs.util"
S="s72$$"
_tm new-session -d -s "$S" -x 160 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- A. version ---
assert_eq '0.10.0' "$(tum -V)" "A: tum -V -> 0.10.0"
assert_eq '0.10.0' "$(tum --version)" "A: tum --version -> 0.10.0"

# --- B. prefix dispatch (trie) ---
out="$(tum bo --help 2>&1)"; assert_contains "$out" "borrow" "B: prefix 'bo' -> borrow"

# --- C. borrow + state in @tum-* options ---
p="$(tum borrow top)"; assert_match "$p" '^%[0-9]+$' "C: borrow top creates a pane"
assert_eq "top" "$(tum_state_get "$p" util)" "C: @tum-util set"
assert_eq "$host" "$(tum_state_get "$p" host)" "C: @tum-host set"
assert_eq "" "$(tum show-options -p -v -t "$p" @tum-state 2>/dev/null)" "C: no @tum-state serialized string"

# --- D. namespace stamp + flip via ns:util ---
tum_state_set "$p" layout "dev:"
tum flip dev:top >/dev/null 2>&1
assert_eq "" "$(tum_state_get "$p" host)" "D: ns:util flip hid the pane"
tum flip dev:top >/dev/null 2>&1
assert_eq "$host" "$(tum_state_get "$p" host)" "D: ns:util flip showed it again"

# --- E. stash: flip parks in the default lot, @tum-session stamped ---
tum flip top >/dev/null 2>&1
assert_eq "$(tum_hidden_session)" "$(tum_state_get "$p" session)" "E: parked pane stamped with the default lot"

# --- F. toggle creates a per-host toggle utility ---
tum flip top >/dev/null 2>&1   # show top again
tp="$(tum toggle logs)"
assert_eq "tum-toggle-${host#%}" "$(tum_state_get "$tp" session)" "F: toggle pane in the per-host lot"

# --- G. complete is idempotent (shown -> no-op) ---
c1="$(tum complete top 2>/dev/null | head -1)"
assert_eq "$p" "$c1" "G: complete top (shown) returns the same pane (no-op)"

# --- H. ls lists panes (with the toggle lot -> session column appears) ---
out_ls="$(tum ls 2>/dev/null)"
assert_contains "$out_ls" "top" "H: ls lists top"
assert_contains "$out_ls" "Session" "H: session column shown (>1 lot)"

# --- I. close with a glob ---
out_close="$(tum close 'log*' 2>&1)"
assert_contains "$out_close" "closed 1 pane" "I: close 'log*' closed the logs toggle pane"

# --- J. save produces a layout-format snapshot ---
out_save="$(tum save 2>/dev/null)"
assert_contains "$out_save" "# session:" "J: save emits a session block"
assert_contains "$out_save" "top: anchor=" "J: save emits a member line"

# --- K. config set + get ---
tum config smoke-key yes >/dev/null 2>&1
assert_eq "yes" "$(tum config smoke-key 2>/dev/null)" "K: config set+get"
_tm set-option -gu @tum-smoke-key 2>/dev/null

# --- L. --session accepted for a pane command (FEAT-3/#3); lot ensured ---
tum flip --session 72L --help >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "L: flip --session accepted (reaches help, not rejected as 'not supported')"
_tm has-session -t 72L 2>/dev/null && ok "L: flip --session ensured lot '72L'" || fail "L: lot '72L' not ensured"
_tm kill-session -t 72L 2>/dev/null || true

# --- M. help shortcut ---
out_h="$(tum help close 2>&1)"; assert_contains "$out_h" "close" "M: help close works"

# --- N. --dry-run traces and skips writes (use the flag; the dispatcher resets the global) ---
err="$(mktemp)"
before="$(_tm list-panes -a -F '#{@tum-util}' | grep -c '^top$')"
tum --dry-run close top >/dev/null 2>"$err"
after="$(_tm list-panes -a -F '#{@tum-util}' | grep -c '^top$')"
assert_eq "$before" "$after" "N: dry-run close killed nothing (before=$before after=$after)"
assert_contains "$(cat "$err")" "(dry-run)" "N: dry-run traced"
rm -f "$err"

# cleanup
tum close --all --yes >/dev/null 2>&1
rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
