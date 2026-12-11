# t/

The test suite. Every step is a standalone bash script run by `t/run.sh` against a **private tmux server socket** (`tum-test`) — never the user's default server. Pure-parser steps (defs, state codec) never call tmux.

## Run

    make test            # every step (PENDING steps print and pass)
    make test-phaseN     # one phase (N = 0..7)
    make test-NN-name    # one step, e.g. make test-15-close
    make server          # start the private tmux test server
    make server-kill     # stop it

## Entries

- **`run.sh`** — the step runner. Sets up `TUM_TEST_SOCKET` / `TUM_BIN`, sources `t/lib/harness.sh`, and runs the named step script.
- **`lib/`** — shared helpers (`assert.sh`, `harness.sh`); see `lib/README.md`.
- **`steps/`** — one script per step; see `steps/README.md`.
