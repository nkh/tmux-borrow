# t/lib/harness.sh — private tmux server management and shared test helpers.
# Tests run against `tmux -L $TUM_TEST_SOCKET -f /dev/null`, NEVER the user's
# default server. Sourced by each step script (after assert.sh).

TUM_TEST_SOCKET="${TUM_TEST_SOCKET:-tum-test}"
TUM_BIN="${TUM_BIN:-tmux}"

# Default the suite to tum's internal numbered-list picker. The production
# default (issue 18) auto-uses tpick when it is on PATH, but the suite needs
# deterministic, tty/fzf-free runs that pipe a choice on stdin, so we opt out
# of the tpick auto-default here. A step that specifically exercises tpick
# can `unset TUM_NO_TPICK` (and provide its own tpick driving). mock_fzf.bash
# sets this too, for explicit per-step use.
export TUM_NO_TPICK="${TUM_NO_TPICK:-1}"

# tum_t <tmux args...> — every tmux call in tests goes through this.
tum_t() { "$TUM_BIN" -L "$TUM_TEST_SOCKET" -f /dev/null "$@"; }

tum_server_start() {
  tum_t new-session -d -s __init 2>/dev/null || true
  # wait until the server actually responds (the first command on a fresh
  # socket can return non-zero for a moment while the server forks)
  local i
  for i in $(seq 1 20); do
    tum_t list-sessions >/dev/null 2>&1 && break
    sleep 0.1
  done
  # The suite asserts on error messages, but tum's error policy is SILENT by
  # default (errors go to a tmux popup or stderr only under --verbose/-v/--popup,
  # because most commands run via key bindings where stderr is lost). Turn verbose
  # ON for the test server so _tum_err emits to stderr and the assertions see it.
  tum_t set-option -g @tum-verbose on 2>/dev/null || true
  return 0
}
tum_server_kill() {
  "$TUM_BIN" -L "$TUM_TEST_SOCKET" kill-server 2>/dev/null || true
}

# Create a fresh host window and echo its single pane id.
tum_new_host_pane() { tum_t new-window -P -n host; }

# Read a managed pane's @tum-state string (empty if unmanaged). The state
# codec in bin/tum (sourced below) exposes tum_state_of / tum_state_get /
# tum_state_has_prefix, which tests call directly against this server; state
# lives in the pane-scope @tum-state option, never in the pane title.

# Echo the current (focused) pane id on the test server.
tum_focused_pane() { tum_t display-message -p '#{pane_id}'; }

# List pane ids across all sessions, one per line.
tum_all_panes() { tum_t list-panes -a -F '#{pane_id}'; }

# tum_wait_for <desc> <timeout-sec> <command...> — poll until <command>
# succeeds (rc 0), 50 ms interval, up to <timeout-sec> seconds. Prints a FAIL
# line through the assert counters when the timeout hits. The event-driven
# replacement for fixed `sleep N` waits: a test waits for an OBSERVABLE effect
# (a pane appears, content lands, geometry changes) instead of guessing how
# long a background process needs.
tum_wait_for() {
  local desc="$1" timeout="$2"; shift 2
  local n=$(( timeout * 20 )) i
  for ((i=0; i<n; i++)); do
    "$@" >/dev/null 2>&1 && return 0
    sleep 0.05
  done
  fail "timed out after ${timeout}s waiting for: $desc"
  return 1
}
