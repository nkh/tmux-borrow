#!/usr/bin/env bash
# t/steps/81-exit.sh — the `exit:` key: close (default) | keep | keep:failed | shell | shell:<cmd>.
#
# `keep`/`keep:failed` set tmux remain-on-exit so the pane persists after the
# command exits (a dead pane `tum ls` labels `dead`). `shell` wraps the command
# so `$SHELL` takes over after it exits (no dead pane). `close` (default) reaps
# the pane. The policy is stamped on `@tum-exit` and derived on demand (no hooks).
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
plan "81 — exit policy (close / keep / shell)"

S="s81$$"
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
tum_ensure_hidden

_tm new-session -d -s "$S" -x 120 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# --- E1: exit:keep -> remain-on-exit on, @tum-exit=keep, pane dead but persisted ---
# (a short sleep, not `true`: _tum_exit_apply sets remain-on-exit right after
# create, but an instantly-exiting command can still race it. `keep` is meant
# for long-running commands; a 0.5s sleep is the realistic, deterministic case.)
printf 'command: sleep\nargs: 0.5\nexit: keep\n' > "$XDG/tum/keepone.util"
kp="$(cmd_borrow keepone)"
sleep 0.8                                       # let the command exit
assert_eq "keep" "$(tum_state_get "$kp" exit)" "exit:keep stamps @tum-exit"
assert_eq "on" "$(_tm show-options -p -t "$kp" -v remain-on-exit 2>/dev/null)" "exit:keep sets remain-on-exit on"
assert_eq "1" "$(_tm display-message -p -t "$kp" '#{pane_dead}')" "exit:keep pane is dead but persisted"

# --- E2: exit:shell -> a shell takes over after the command; pane alive ---
printf 'command: true\nexit: shell\n' > "$XDG/tum/shellone.util"
sp="$(cmd_borrow shellone)"
sleep 0.3
assert_eq "shell" "$(tum_state_get "$sp" exit)" "exit:shell stamps @tum-exit"
assert_eq "0" "$(_tm display-message -p -t "$sp" '#{pane_dead}')" "exit:shell pane is alive (shell took over)"
cur="$(_tm display-message -p -t "$sp" '#{pane_current_command}')"
[[ "$cur" == *sh ]] && ok "exit:shell runs a shell after the command (cur=$cur)" \
                    || fail "exit:shell: expected a shell, got cur=$cur"

# --- E3: default (close) -> @tum-exit=close, remain-on-exit off ---
printf 'command: sleep\nargs: 3000\n' > "$XDG/tum/closeone.util"
cp="$(cmd_borrow closeone)"
assert_eq "close" "$(tum_state_get "$cp" exit)" "default policy stamps @tum-exit=close"
roe3="$(_tm show-options -p -t "$cp" -v remain-on-exit 2>/dev/null)"
[[ "$roe3" != "on" ]] && ok "default (close) leaves remain-on-exit off" \
                     || fail "default (close) set remain-on-exit on unexpectedly"

# --- E4: ls labels a dead keep pane as 'dead' ---
out="$(cmd_ls 2>/dev/null)"
assert_contains "$out" "dead" "ls labels the dead keep pane as 'dead'"

# --- E5: keep:failed -> stamps @tum-exit=keep:failed, remain-on-exit on, dead ---
# A clean-exit (sleep then 0) keep:failed pane persists like keep until cleanup.
# (A short sleep, not `true`: _tum_exit_apply runs AFTER split-window starts the
# command, so an instantly-exiting command can race remain-on-exit and be reaped
# before the option lands — same reason E1 uses `sleep 0.5`.)
printf '#!/bin/sh\nsleep 0.5\nexit 0\n' > "$XDG/kf-clean.sh"; chmod +x "$XDG/kf-clean.sh"
printf 'command: %s/kf-clean.sh\nexit: keep:failed\n' "$XDG" > "$XDG/tum/kfone.util"
kf="$(cmd_borrow kfone)"
sleep 0.8
assert_eq "keep:failed" "$(tum_state_get "$kf" exit)" "exit:keep:failed stamps @tum-exit"
assert_eq "on" "$(_tm show-options -p -t "$kf" -v remain-on-exit 2>/dev/null)" "exit:keep:failed sets remain-on-exit on"
assert_eq "1" "$(_tm display-message -p -t "$kf" '#{pane_dead}')" "exit:keep:failed pane is dead but persisted"
assert_eq "0" "$(_tm display-message -p -t "$kf" '#{pane_dead_status}')" "exit:keep:failed clean exit -> status 0"

# --- E6: cleanup --dead respects keep:failed -------------------------------
# A CLEAN-exit keep:failed pane is reaped; a FAILED-exit one is kept.
printf '#!/bin/sh\nsleep 0.5\nexit 1\n' > "$XDG/kf-fail.sh"; chmod +x "$XDG/kf-fail.sh"
printf 'command: %s/kf-fail.sh\nexit: keep:failed\n' "$XDG" > "$XDG/tum/kffail.util"
kff="$(cmd_borrow kffail)"
sleep 0.8
assert_eq "1" "$(_tm display-message -p -t "$kff" '#{pane_dead}')" "false keep:failed pane is dead"
st6="$(_tm display-message -p -t "$kff" '#{pane_dead_status}')"
[[ "$st6" != "0" ]] && ok "E6: false keep:failed exit status is non-zero ($st6)" \
                  || fail "E6: expected non-zero exit status, got 0"
out6="$(cmd_check --dead)"
assert_not_contains "$(_tm list-panes -a -F '#{pane_id}')" "$kf" "E6: clean-exit keep:failed pane reaped"
assert_contains   "$(_tm list-panes -a -F '#{pane_id}')" "$kff" "E6: failed-exit keep:failed pane kept"

# --- E7: cleanup --dead leaves a `keep` pane alone (persist = no auto-reap) -
printf 'command: sleep\nargs: 0.5\nexit: keep\n' > "$XDG/tum/keepclean.util"
kc="$(cmd_borrow keepclean)"
sleep 0.8
assert_eq "1" "$(_tm display-message -p -t "$kc" '#{pane_dead}')" "E7: keep pane is dead"
out7="$(cmd_check --dead)"
assert_contains "$(_tm list-panes -a -F '#{pane_id}')" "$kc" "E7: keep pane NOT reaped by --dead"
