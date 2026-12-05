#!/usr/bin/env bash
# t/steps/92-layout-utility.sh — #11: layout `utility=<name>` member directive.
# A member with utility=<name> runs that .util's command/args even when the
# member name differs from the utility name (the member name is the stamped
# handle for `tum flip`). A layout `args=` overrides the .util's args. Both
# bash and perl.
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

plan "92 — #11 layout utility= member directive"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/logs.util"
# member 'monitor' runs logs.util via utility= (member name != utility name)
cat > "$XDG/tum/mon.layout" <<'EOF'
monitor: utility=logs, side=right, size=40%
EOF
# layout args=999 overrides logs.util's args=1000
cat > "$XDG/tum/over.layout" <<'EOF'
monitor: utility=logs, args=999, side=right, size=40%
EOF

mk_host() {
  local tag="$1"
  _tm new-session -d -s "s92$tag" -x 100 -y 24
  TUM_TARGET_PANE="$(_tm new-window -P -F '#{pane_id}' -t "s92$tag" -n w)"
}

# T1: utility=<name> resolves the .util by the utility name; the member name is
# the stamped handle (util=monitor), and the utility's command (sleep) runs.
mk_host t1
cmd_borrow mon >/dev/null
mpane="$(_tm list-panes -t s92t1 -F '#{pane_id}	#{@tum-util}' | awk -F'\t' '$2=="monitor"{print $1}')"
assert_match "$mpane" '^%[0-9]+$' "T1: utility=logs member 'monitor' created"
assert_eq "monitor" "$(tum_state_get "$mpane" util)" "T1: stamped util=monitor (member name, not utility name)"
pid="$(_tm display-message -p -t "$mpane" '#{pane_pid}')"
pargs="$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)"
assert_contains "$pargs" "sleep" "T1: runs logs.util's command (sleep)"
assert_contains "$pargs" "1000" "T1: uses the .util's args (1000)"

# T2: layout args= overrides the .util's args (999, not 1000).
mk_host t2
cmd_borrow over >/dev/null
mpane="$(_tm list-panes -t s92t2 -F '#{pane_id}	#{@tum-util}' | awk -F'\t' '$2=="monitor"{print $1}')"
assert_match "$mpane" '^%[0-9]+$' "T2: override layout member created"
pid="$(_tm display-message -p -t "$mpane" '#{pane_pid}')"
pargs="$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null)"
assert_contains "$pargs" "999" "T2: layout args=999 overrides the .util's args"
assert_not_contains "$pargs" "1000" "T2: the .util's args=1000 is overridden"
