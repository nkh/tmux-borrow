# examples/

Copy-and-adapt definitions and demo scripts. To use a `.util` / `.layout`, copy it (and any member utilities it names) into `~/.config/tum/`:

    cp examples/simple.util ~/.config/tum/
    tum borrow simple

## Utility definitions (`.util`)

- **`simple.util`** — the minimal utility: `command: htop`, `slot: 1`. The smallest valid definition; start here.
- **`log-tail.util`** — a utility that prompts at create time: `input: file` declares a placeholder, `{{file}}` in `args` is filled from the prompt when you run `tum borrow --new log-tail`. Re-borrowing never re-prompts.
- **`full-demo.util`** — every field exercised (command, args with a placeholder, cwd, slot, input, `use-process-env`, env-var defaults), plus a long commented discussion of the args-tokenization design space.
- **`shell.util`**, **`top.util`**, **`logs.util`** — the three member utilities referenced by `multi-utility.layout`. Borrow alone or as part of the layout.








## Layout definitions (`.layout`) — several utilities at once

Borrow a layout two ways: `tum borrow <name>` (members must be installed in `~/.config/tum/`), or `tum borrow <path/to/file.layout>` — when borrowed **by path**, member utilities are also resolved **beside the layout file**, so a self-contained directory (the layout + its member `.util` files) works with no install step:

    tum borrow examples/multi-utility.layout   # finds shell/top/logs.util beside it

- **`multi-utility.layout`** — three members (`shell`, `top`, `logs`) all anchored on the host on different sides. The three `*.util` files sit beside it, so `tum borrow examples/multi-utility.layout` works as-is; or copy all four into `~/.config/tum/` and `tum borrow multi-utility`.
- **`dev.layout`** — two members (`simple`, `top`) where `top` is **anchored on `simple`** (not on the host), so it nests below the htop pane — demonstrates the `anchor=<member>` tree-building feature. `simple.util` and `top.util` sit beside it (and already in this directory).








## Scripts

- **`quickstart.sh`** — get tum running in under a minute: checks tmux ≥ 3.2 and `tum` on PATH, drops starter utilities into `~/.config/tum/`, wires the chooser with zero extra installs, prints the first commands. Run it from inside tmux.
- **`adhoc-cli.sh`** — **create a utility directly on the command line, no `.util` file**: demonstrates `tum borrow --new [NAME] -- COMMAND [ARGS...]` and `tum borrow [NAME] -- COMMAND [ARGS...]`, including naming the ad-hoc utility (e.g. `tum borrow --new logs -- tail -F /var/log/syslog`). Run it from inside tmux.
