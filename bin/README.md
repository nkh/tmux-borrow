# bin/

The single executable for the project.

## Entries

- **`tum`** — the whole manager, in one bash file (~1,500 lines). It is both the CLI you run (`tum borrow htop`) and a sourceable library: every command is a `cmd_*` function, the state codec is `tum_state_*`, the tmux wrapper is `_tm`, and the file dispatches only when executed directly (the last line). Sourced by the test suite so the tests call `cmd_borrow` / `cmd_close` / … in-process against a private tmux socket.








`make install` copies this to `$(PREFIX)/bin/tum`. Run `tum --help` for the command index, or `tum <command> --help` for a synopsis drawn from the matching `man/tum-<command>.1.md` source.
