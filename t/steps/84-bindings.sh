#!/usr/bin/env bash
# t/steps/84-bindings.sh — `tum bindings` is a READ-ONLY listing. Default is
# LIVE (tmux list-keys on this server); --reference is the suggested keymap.
# `--popup` wraps either view in a read-only display-popup. It NEVER runs a
# binding — registering/running is tum-register-bindings' job, not bindings'.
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
plan "84 — tum bindings (read-only; live default, --reference suggested)"

S="s84$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/alpha.util"
tum_ensure_hidden
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
cmd_borrow alpha >/dev/null
# keymap state for the live view: register the defaults (the blessed path)
"$HERE/../scripts/tum-register-bindings" --defaults >/dev/null 2>&1

# --- B1: `bindings` prints the LIVE listing to stdout ---
lst="$(cmd_bindings 2>/dev/null)"
assert_contains "$lst" "REGISTERED on this server" "bindings header says (live)"
assert_contains "$lst" "tum borrow" "bindings lists the borrow command"
assert_contains "$lst" "tum close"  "bindings lists the close command"
assert_contains "$lst" "tum-root"   "bindings shows the tum-root table"
assert_contains "$lst" "pop the top of the stack" "bindings describes what each key does"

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

# --- B5: --reference is the suggested map (read-only too) ---
before="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
ref="$(cmd_bindings --reference 2>/dev/null)"
assert_contains "$ref" "SUGGESTED keymap" "--reference header says SUGGESTED"
after="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
assert_eq "$before" "$after" "--reference changes nothing (read-only)"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
