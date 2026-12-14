# tmux-borrow

A small orchestration layer over tmux that borrows long-running utilities — file managers, log tails, REPLs, database consoles, monitors, debuggers — beside the pane you are working in, hides them out of the way, brings them back, and closes them, all without restarting the process. It groups utilities into named layouts, hands a utility off to another session with push/pop, and adopts any existing pane as a temporary utility with adopt.

> **New here?** [GETTING_STARTED.md](GETTING_STARTED.md) gets you running in about two minutes — one setup script and a few one-line examples you can run as you read. This README is the reference.

## Core model

### State lives in tmux pane options, not a database

Every managed pane carries its state as a set of pane-scope tmux user options, one per field, all named `@tum-<field>`: `@tum-util`, `@tum-host`, `@tum-home`, `@tum-slot`, `@tum-geometry`, `@tum-src`, `@tum-layout`, `@tum-session`, `@tum-push`, and `@tum-position`. They are set with `tmux set-option -p` and read with `tmux show-options -p`; the full pane set is scanned in a single batched `tmux list-panes -a -F` call with a tab-delimited format, so there is no per-field round-trip and no serialized state string to re-parse.

```sh
$ tmux show-options -p -t %5 @tum-util
simple
$ tmux show-options -p -t %5 @tum-host
%5
```

Programs cannot overwrite tmux user options, so state is immune to curses apps (`htop`, `vim`, `less`, …) that re-assert the pane title, and the pane title stays free for the program or the user. Pane options travel with the pane across `move-pane`/`join-pane`, including across sessions. Static configuration (the chooser script, the status glyphs, the hidden-session name) lives in `@tum-*` global options. There is no external database, no index file, no metadata directory — the hidden session's pane list (`tmux list-panes -a`) is the complete state.

### A utility is one pane; a layout is a group

A utility is always a single tmux pane. A layout is a named group of utilities; borrowing a layout borrows all its members into the host window at once. Borrowing moves a pane with `join-pane`/`move-pane` — the process is moved, not restarted, so a running `htop` or REPL keeps its history and state.

```sh
$ tum borrow simple          # one utility beside the host pane
$ tum borrow editor+term     # a layout: both members beside the host
```

### Hide parks, close panes

Hide (`move-pane` to the hidden session) is non-destructive and reversible: the process keeps running and the pane comes back with `tum flip`. Close (`kill-pane`) destroys the pane and all its state. The exit policy — set per utility with the `exit:` key in a `.util` (stamped on `@tum-exit`) — controls what happens when the utility's *own command* exits (not `tum close`): `close` (the default) lets tmux destroy the pane; `keep` turns on remain-on-exit so the pane sticks around (a finished build you want to read); `keep:failed` is `keep` but `tum check --dead` reaps it only on a clean exit (status 0), so a failed run is preserved for inspection; `shell` / `shell:<cmd>` hand the pane to a shell when the utility exits. See `tum-formats`(5) and `docs/getting-acquainted.md`.

```sh
$ tum flip 1                 # hide slot 1 (parked in the hidden session)
$ tum flip 1                 # show it again — same pane, same process
$ tum flip                   # no slot: hide a shown thing, or show a hidden one (toggles)
$ tum close                  # = tum close --multi: pick a pane and close it
```

`tum flip` with no slot toggles in both directions: it hides a shown utility, or — if nothing is shown — brings back a hidden one (a chooser if several are parked). Hide is hardened so parking a pane never fails with "pane too small" under `aggressive-resize`; a failed move is reported and never leaves a shown pane mislabeled as hidden.

### Pool and owned utilities

Every tum instance is one of two types, set when it is created and shown in the `Type` column of `tum ls`:

- **pool** (the default) — no home host; any host can borrow it. `tum borrow` reuses a hidden pool instance for the current host before creating one, and a second host can claim a hidden pool instance by name. This is the common case (a shell, an htop) you want available wherever you are working.
- **owned** — bound to one home host; flip-flop returns it only to that host. Another host cannot take it by name (the borrow is denied, and that host gets a fresh pool instance instead). This is for utilities that must stay private to one window (a project file manager, a per-window REPL).








Nothing is owned automatically. `tum borrow` creates pool instances by default; pass `--owned` to bind the instance to the current host. `tum borrow` reuses a hidden instance first; `tum borrow --new <name>` skips reuse and creates a fresh instance.

```sh
$ tum borrow logs            # pool: any host can reuse this logs pane
$ tum borrow --new repl      # a fresh POOL repl (any host can flip it in)
$ tum borrow --owned --new repl   # an OWNED repl bound to this host
$ tum borrow                 # no name -> open the chooser
```

### Ad-hoc utilities from the command line

You do not need a `.util` file for a one-off. Append `-- <command...>` to `tum borrow` (pool, or owned with `--owned`) and the command runs in a new managed pane you can flip, position, and close like any utility. Give a name before `--` (or `--run`, its synonym) to name it (otherwise it takes the command's basename). `--new` before the name forces a fresh instance (no reuse).

```sh
$ tum borrow -- htop                           # pool utility named 'htop'
$ tum borrow --owned -- htop                   # owned utility named 'htop'
$ tum borrow logs -- tail -F /var/log/syslog   # pool utility NAMED 'logs'
$ tum borrow --run bash                        # --run is a synonym for --
$ tum borrow --owned db -- bash -lc 'psql -h pg -U postgres'   # owned 'db' running psql
```

See `examples/adhoc-cli.sh` for a runnable demo.

### tum swap and short options

`tum borrow -- <cmd...>` is the ad-hoc create form: a fresh managed pane every time (no reuse), so `tum borrow -- top` twice gives two `top` panes with distinct slots. `--bg` (or `--background`) creates the pane hidden — parked in the lot instead of shown beside the host — so `tum borrow --bg -- make test` starts a build out of the way and you `tum flip` it in to watch; `--name N` names it so `tum flip N` finds it (`tum borrow --bg --name watch -- make watch`).

`tum swap [[out] in]` exchanges a utility with a hidden one and preserves the outgoing pane's place — it parks the outgoing pane (capturing its geometry and side) and brings the hidden target back into that exact spot. It differs from `tum flip`, which only hides or shows beside the host: swap keeps the position and size. With no argument the incoming is picked from every hidden pane; with one `name|slot` that hidden pane is brought in (the focused utility goes out); with two `out in` the named shown `out` goes out and the named hidden `in` comes in. The outgoing must be a borrowed utility (the host itself cannot be parked — use `tum flip` to bring a hidden pane in without parking anything). See `man tum-swap`.

```sh
$ tum borrow -- htop                 # a fresh ad-hoc htop beside the host
$ tum swap logs                      # park the focused utility, bring hidden `logs` into its place
$ tum swap                           # pick the incoming from every hidden pane
$ tum swap beta alpha                # park the shown `beta`, bring the hidden `alpha` in (named out + in)
```

The common flags have short forms. `--position` is `-p` and `--picker` is `-P` (capital) — the two can appear on one command (`tum borrow -P -p right`), so they do not share a letter. Also: `--owned` (borrow), `--new` `-n` (borrow/toggle), `--popup` `-u`, `--set` `-s`, `--tag` `-t`, `--dry-run` `-d`, `--json` `-j`, `--help` `-h`.

### Several utilities at once: layouts and positioning

A layout borrows several utilities together (see `examples/multi-utility.layout`). Borrow a layout by name (`tum borrow multi-utility`, members in `~/.config/tum/`) or **by path** (`tum borrow examples/multi-utility.layout`) — when borrowed by path, member utilities are also resolved beside the layout file, so a self-contained directory works with no install step. With several utilities shown in one window, the context-aware commands (`flip`, `position`, `close`) open a chooser to pick which one — or you name it explicitly to skip the chooser:

```sh
$ tum borrow multi-utility                    # attach shell + top + logs at once
$ tum position left logs                      # reposition 'logs' directly (no chooser)
$ tum position right                          # several shown -> chooser picks which
$ tum close                                   # multi-picker over every managed pane
```

### One hidden session

A single hidden session (`@tum-hidden-session`, default `tum-hidden`) parks hidden and pushed panes. Any session can borrow from it, so a utility hidden in one session can be shown in another.

### Multiple utilities and layouts per host

Several utilities and several layouts may attach to one host simultaneously, and multiple instances of one utility are allowed. Each managed pane carries its own `@tum-*` options, so they never collide.

### The manager owns only what it can prove

A pane is managed only if its `@tum-util` option is set on a verified live pane id. Orphans — a half-dead binding where the host pane is gone but the utility pane is alive — are detected lazily, marked `!`, and left in place for the user to re-borrow or close.

```sh
$ tum check                  # list orphans (host gone, utility still alive)
! simple         host=%5 gone (pane %7)
```

### Working panes are never touched

Borrowing and hiding never overwrite, save, restore, or destroy ordinary working panes. Only panes tmux-borrow created (or adopted via `adopt`) are managed.

## Requirements

- **tmux ≥ 3.2.** The binding constraint is `display-popup`, used for the chooser overlay, which requires tmux 3.2. Pane-scope user options (the state store) require tmux 3.0+, so state storage does not gate the version.
- Bash 4+ (associative arrays). `tum` enforces this at startup and exits with a clear message on an older bash. Linux for named adopt's `/proc/$pid/` capture; anonymous adopt and all other commands work anywhere tmux does.








## Install

```sh
make man        # render man/*.md -> man/*.1 / man/*.5 (pandoc, or scripts/md2man.awk)
make install    # bin/tum -> $(PREFIX)/bin; scripts/ -> $(PREFIX)/lib/tum and share/tum; manpages -> $(PREFIX)/share/man
```

`make install` also writes a commented default config to `~/.config/tum/config` (respecting `XDG_CONFIG_HOME`) the first time — it never overwrites an existing one. To create or regenerate it by hand:

```sh
tum config --init     # writes ~/.config/tum/config (refuses to overwrite)
tum config --load     # re-read the file into the live tmux server after edits
tum config            # print the schema: every key, its value, default, status
tum config popup-size 100x40   # set one key live AND persist it to the file
```

Registering the keymap is deliberate: the shipped `tum-bindings.conf` is the project's *suggested* map (complete, every verb bound) — you take it as-is, copy and edit it, or register your own file, with **`tum-register-bindings`** (installed next to `tum`):

```sh
tum-register-bindings              # menu: take defaults / copy & edit / own file
tum-register-bindings --defaults   # the shipped keymap as-is
tum-register-bindings --copy       # copy to ~/.config/tum/, rekey in $EDITOR, register
tum-register-bindings --unregister # remove every tum binding from this server
```

`source-file` in your `tmux.conf` is the manual equivalent (what `--defaults` prints; `--permanent` appends it for you). `tum bindings` then lists what is *really registered* on this server — live, from `tmux list-keys`; `tum bindings --reference` lists the suggested keymap. The two differ on purpose.

The completion goes in your `.bashrc`:

```sh
# in ~/.bashrc:
source $(PREFIX)/share/tum/tum-completion.bash
```

The completion file is **auto-generated** from tum's command registry by `scripts/gen-completion.sh` (`bash scripts/gen-completion.sh` regenerates it; `--check` reports whether the checked-in file is in sync). Re-run it after adding or removing a command, so completion can never drift from the dispatcher.

The completion is **per-command** (issue 14): `tum close --<TAB>` offers close's options (`--multi --all --yes --orphans --session --picker`), `tum ls --<TAB>` offers `--color --popup`, `tum config --<TAB>` offers `--schema --load --init`, and so on; `tum --<TAB>` offers the global options. A file-path argument (e.g. `tum borrow ./my<TAB>`) uses bash file completion, which honors `LS_COLORS` — so `.util`/`.layout` files are colored in the candidate list when your `LS_COLORS` assigns those extensions a color. Bare utility/layout names (without the extension) cannot be colored by bash completion natively (the ANSI codes would be inserted into the line), which is why the bare-name list stays plain.

Definitions (utilities and layouts) live in `~/.config/tum/` (`XDG_CONFIG_HOME` is respected); see `man tum-formats` for the file format and `man tum-keymap` for the full key scheme. `tum` reads the chooser via the `@tum-chooser` tmux option (default `tum-chooser` on `PATH`); when that is unset it uses tpick (`@tum-picker`, default `tpick`), and `@tum-popup` (env `TUM_POPUP`) floats that chooser in a tmux popup.

## Repository layout

Each directory has its own `README.md` describing what is in it:

| Directory | Contents |
| --- | --- |
| `bin/` | the single-file `tum` executable (CLI + sourceable library) |
| `scripts/` | the chooser, keymap, completion, manpage renderers, release tooling |
| `man/` | manpage sources (`*.md`) + rendered roff (`*.1`/`*.5`); `tum <cmd> --help` reads the sources |
| `examples/` | starter `.util` / `.layout` definitions + `quickstart.sh` and `adhoc-cli.sh` demos |
| `docs/` | requirements, design rationale, implementation notes, roadmap |
| `t/` | the test suite (`run.sh`, `lib/`, `steps/`) — `make test` runs it on a private socket |

## Documents

| File | Contents |
| --- | --- |
| `docs/design-overview.md` | The one-page design orientation: what tum is, the mental model, the state model, the command surface, and the dispatcher. Start here. |
| `docs/architecture.md` | The maintainer's architecture: the large code blocks, the Bash/Perl parity, the `@tum-*` protocol, and the key invariants and gotchas. |
| `docs/requirements.md` | The spec (source of truth): core model, state representation, definitions, borrowing, flip-flop, hide/close, push/pop, adopt, layouts, chooser, status glyphs, listings, orphan handling, command summary, help & manpages. |
| `docs/getting-acquainted.md` | The long-form user guide: the mental model, every command with the idea and use cases behind it, the `.util`/`.layout` format, the exit policy, the keymap, and a worked session. Read this after `GETTING_STARTED.md`. |
| `docs/commands-audit.md` | Command overlap and gap audit: which commands are intentional aliases vs redundant, and which capabilities (hide, resize, stack, export) have no command yet. |
| `docs/implementation.md` | The implementation: the single-file dispatcher, the `tum-tmux` and `tum-state` function groups, the chooser contract, the keymap, and how state is encoded in the per-field `@tum-*` pane options. |
| `docs/dynamic-layouts.md` | Dynamic layouts: assembling a layout at run time from a script, and the `reuse=`/`command=` layout member attributes. |
| `docs/book/` | The guided-tour book (mdbook): 12 chapters + appendices, 4 written so far. `make book` builds it, `make book-serve` serves it live at `localhost:3000`, `make book-show` serves it headless on `0.0.0.0:3000`. |
| `docs/design-rationale.md` | The *why*: design lineage, related-work survey, component-reuse choices, command-surface rationale, and validation scenarios. |
| `docs/historical/` | The roadmaps that got us here (the phase-3 build plan, etc.). |
| `man/*.md` | Manpage sources (rendered by `make man`): `tum`(1), one `tum-<cmd>`(1) per subcommand, `tum-formats`(5) (the `.util`/`.layout` format), `tum-keymap`(5) (the full keymap), `tum-bindings`(1). The user guide and keymap live here, not in `docs/`. |

## License

tmux-borrow is free software released under your choice of the **GNU General Public License, version 3 or later**, or the **Artistic License 2.0**. You may use it under the terms of either license, at your option. See `LICENSE` for the full texts of both.
