# t/lib/

Shared helpers sourced by every step script in `t/steps/`.

## Entries

- **`assert.sh`** — minimal assertion helpers: `plan`, `ok`, `fail`, `skip` (a SKIP counts as passed, used when an optional tool like tpick is absent), `assert_eq`, `assert_contains`, `assert_not_contains`, `assert_match`, `assert_status`, `assert_pane_state`. An EXIT trap prints the `-- N passed, M failed --` tally and exits non-zero if any assertion failed.
- **`harness.sh`** — the tmux test harness. `TUM_BIN` defaults to `tmux`; `tum_t <args>` runs tmux against the `TUM_TEST_SOCKET` socket (`tmux -L tum-test -f /dev/null …`). Provides `tum_server_start` / `tum_server_kill`, `tum_new_host_pane`, `tum_focused_pane`, `tum_all_panes`, and read accessors for the pane-scope `@tum-state` option. The step scripts `source ../bin/tum` to call `cmd_*` functions in-process.
