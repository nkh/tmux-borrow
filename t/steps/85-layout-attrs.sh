#!/usr/bin/env bash
# t/steps/85-layout-attrs.sh — layout member attrs: `command=<cmd>` and `reuse=yes`.
#
# `command=<cmd>` makes a member ad-hoc: it runs the command verbatim with no
# `.util` file (inheriting the host's cwd/env). `reuse=yes` brings a hidden
# instance of the member's utility into the group instead of spawning a
# duplicate; if none is hidden, it creates fresh and says so on stderr.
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
plan "85 — layout member attrs (command= adhoc, reuse=yes)"

S="s85$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/alpha.util"
tum_ensure_hidden

# find the pane id carrying a given @tum-util (one expected)
_find_pane_by_util() {
  _tm list-panes -a -F '#{pane_id}:#{@tum-util}' | awk -F: -v u="$1" '$2==u{print $1; exit}'
}

# --- A: a `command=<cmd>` member creates a pane with no .util file ------------
cat > "$XDG/tum/attrs.layout" <<'EOF'
layout_id: attrs
adhoc1: command=sleep 3000, side=right, size=50%
EOF
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

cmd_borrow attrs >/dev/null
adhoc1="$(_find_pane_by_util adhoc1)"
assert_match "$adhoc1" '^%[0-9]+$' "command= member created a pane"
assert_eq "adhoc1" "$(tum_state_get "$adhoc1" util)" "command= member util = member name"
assert_eq "$host" "$(tum_state_get "$adhoc1" host)" "command= member bound to host"
assert_eq "sleep" "$(_tm display-message -p -t "$adhoc1" '#{pane_current_command}')" "command= member ran the command (sleep)"

# --- B: `reuse=yes` brings a hidden instance into the group (no duplicate) ----
_tm kill-session -t "$S" 2>/dev/null || true
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
alpha="$(cmd_borrow alpha)"
aslot="$(tum_state_get "$alpha" slot)"
cmd_flip "$aslot" >/dev/null                    # hide alpha (parked)
assert_eq "" "$(tum_state_get "$alpha" host)" "alpha hidden before reuse borrow"

cat > "$XDG/tum/reuse.layout" <<'EOF'
layout_id: reuse
alpha: reuse=yes, side=right, size=50%
EOF
err="$(cmd_borrow reuse 2>&1 >/dev/null)"
# 0.10.0: reuse is silent by default (the notice is --verbose-gated).
assert_eq "" "$err" "reuse=yes is silent (no 'reusing hidden instance' noise)"
# the original alpha pane is now shown at the host (brought back, not duplicated)
assert_eq "$host" "$(tum_state_get "$alpha" host)" "reused alpha is shown at host"
cnt="$(_tm list-panes -a -F '#{pane_id}:#{@tum-util}' | awk -F: -v u=alpha '$2==u' | wc -l | tr -d ' ')"
assert_eq "1" "$cnt" "reuse did not create a duplicate alpha pane"

# --- C: `reuse=yes` with no hidden instance creates fresh and says so ---------
_tm kill-session -t "$S" 2>/dev/null || true
_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"
err="$(cmd_borrow reuse 2>&1 >/dev/null)"        # no alpha existing this time
assert_eq "" "$err" "reuse fresh-create is silent (no 'creating fresh' noise)"
cnt="$(_tm list-panes -a -F '#{pane_id}:#{@tum-util}' | awk -F: -v u=alpha '$2==u' | wc -l | tr -d ' ')"
assert_eq "1" "$cnt" "reuse fresh-create made exactly one alpha"
