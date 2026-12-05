#!/usr/bin/env bash
# t/steps/84-bindings.sh — `tum bindings` is a READ-ONLY list (stdout) of every
# key binding, parsed from tum-bindings.conf (the same source as the keymap and
# `tum bindings`). `--popup` wraps the same text in a read-only display-popup.
# It NEVER runs a binding — it is read-only.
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
plan "84 — tum bindings (read-only list from tum-bindings.conf)"

S="s84$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/alpha.util"
tum_ensure_hidden
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
cmd_borrow alpha >/dev/null

# --- B1: `bindings` prints every binding from tum-bindings.conf to stdout ---
lst="$(cmd_bindings 2>/dev/null)"
assert_contains "$lst" "tum borrow" "bindings lists the borrow binding"
assert_contains "$lst" "tum close"  "bindings lists the close binding"
assert_contains "$lst" "tum-root"   "bindings shows the tum-root table"

# --- B2: `bindings` is registered in the dispatcher ---
assert_eq "OK bindings" "$(_tum_cmd_resolve bindings)" "bindings is a registered command"

# --- B3: `bindings` is read-only — it never runs a binding (no pane state change) ---
before="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
rc=0; cmd_bindings >/dev/null 2>&1 || rc=$?
assert_eq 0 "$rc" "bindings exits 0 (it does not pick or run anything)"
after="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
assert_eq "$before" "$after" "bindings changes nothing (read-only)"

# --- B4: `--popup` is read-only too; headless (no client) falls back to stdout ---
rc=0; out="$(cmd_bindings --popup 2>/dev/null)" || rc=$?
assert_eq 0 "$rc" "bindings --popup exits 0 (headless -> stdout fallback)"
assert_contains "$out" "tum borrow" "bindings --popup shows the list (stdout fallback in headless)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
