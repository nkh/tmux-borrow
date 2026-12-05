#!/usr/bin/env bash
# t/steps/100-picker-ls-rows.sh — PICK-2: picker items render as full `tum ls`
# rows via one shared formatter (not the thin "util (state)" label), and the
# perl namespace gap (close picker dropping the layout prefix) is gone.
#
# Drives the internal numbered-list chooser (TUM_NO_TPICK=1) so the item labels
# are printed to stderr as `N) <key>\t<label>`, and asserts the label carries
# the ls columns (Type/State/...) and — for a borrowed layout — the layout id.
# Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "100 — PICK-2: picker items are full tum ls rows"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
export TUM_NO_TPICK=1            # internal numbered-list chooser; labels on stderr
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\nslot: 1\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 3000\nslot: 2\n' > "$XDG/tum/logs.util"
# a one-member layout so a borrowed pane carries a layout id (namespace)
cat > "$XDG/tum/dev.layout" <<'EOF'
layout_id: dev
editor: anchor=host, side=right, size=30%, command=sleep 3000
EOF
tum_ensure_hidden
S="s100$$"
_tm new-session -d -s "$S" -x 140 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
IMPL="${TUM_IMPL:-bash}"

# --- A. close picker label is a full ls row: has Type (pool/owned) + State ---
cmd_borrow top >/dev/null 2>&1
cmd_borrow logs >/dev/null 2>&1
# `tum close` (bare) opens the multi chooser; feed "1" to pick the first, capture
# the numbered list (with labels) from stderr+stdout.
out="$(printf '1\n' | tum close 2>&1)"
assert_contains "$out" "pool"        "$IMPL: close picker label has the Type column (pool)"
assert_contains "$out" "shown"       "$IMPL: close picker label has the State column (shown)"
assert_not_contains "$out" "(shown)" "$IMPL: close picker label is not the old 'util (state)' form"
# clean slate for the next section
tum close --all --yes >/dev/null 2>&1

# --- B. layout namespace survives into the picker (perl gap fixed) ---
# Borrow the dev layout (member 'editor' -> dev:editor) plus a second utility so
# the single-select perl close picker actually opens (it auto-picks on 1 item).
cmd_borrow dev >/dev/null 2>&1
cmd_borrow top >/dev/null 2>&1
out="$(printf '1\n' | tum close 2>&1)"
assert_contains "$out" "dev"          "$IMPL: close picker shows the layout id 'dev' (namespace kept)"

# --- C. flip picker label is a full ls row too ---
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w2)"; export TUM_TARGET_PANE="$host"
cmd_borrow top >/dev/null 2>&1; cmd_borrow logs >/dev/null 2>&1
_tm select-pane -t "$host" 2>/dev/null      # host focused -> flip opens the chooser
out="$(printf '1\n' | tum flip 2>&1)"
assert_contains "$out" "pool"        "$IMPL: flip picker label has the Type column"

rm -rf "$XDG"
_tm kill-session -t "$S" 2>/dev/null || true
