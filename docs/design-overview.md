# tum — Design Overview

> **Start here.** This document is the one-page-and-change orientation to tum: what it is, the mental model behind its commands, how state is stored, and how the pieces fit together in a real session. It is the entry point to the design record — for the full spec see `requirements.md`, for the *why* see `design-rationale.md`, for how the code is built see `implementation.md` and `architecture.md`, and for per-command usage see the man pages in `man/`.

## 1. What tum is

tum is a tmux companion that lets you **borrow** utility panes — a shell, `htop`, a log tailer, a REPL — and park them beside the pane you are working in, then **flip** them in and out of view without ending the process. A borrowed utility keeps running when hidden; bringing it back is a keystroke, not a restart, so its scrollback, working directory, and process state survive. The goal is to make a tmux workspace feel like an IDE with tool windows: utilities attach to a host pane, each bound to a flip slot, and the same utility can be re-shown from any host that borrows it.

tum is a single Bash program (`bin/tum`) driven by a prefix-matching dispatcher. It talks to tmux through one wrapper (`_tm`) and stores all of its state in tmux pane-scope user options named `@tum-*`, so there is no separate database or sidecar file — the tmux server itself is the source of truth. A Perl port (`bin/tum.pl`) tracks the Bash implementation feature-for-feature.

## 2. The mental model

**Host and borrowed pane.** The pane you are focused on is the *host*. When you borrow a utility, tum creates (or reuses) a pane and attaches it beside the host with `join-pane`/`move-pane`. The host pane is recorded on the borrowed pane as `@tum-host`, so tum always knows which host a utility belongs to.

**Pool vs. owned.** A *pool* utility is shared: any host can borrow it, and a hidden pool instance is available to the next host that asks. An *owned* utility (`tum borrow --owned`) has its `home` set to the host that created it; flip-flop returns it only to that host. Pool is the default for every create (`tum borrow`, or `tum borrow --new` for a fresh instance with no reuse); owned is opt-in via `--owned`, for utilities that must stay private to one host.

**The stash.** Hiding a utility does not destroy it. tum moves the pane into a dedicated *stash* session (`tum-<name>`, tagged `@tum-managed 1`) with `move-pane`; showing it moves it back with `join-pane`. Because tmux moves the pane rather than re-running the command, the process and its state are preserved across every hide/show. Empty stash sessions are closed so the lot stays tidy.

**Flip slots.** Each borrowed utility can be bound to a flip tag (any length) via the `.util` file's `slot:` field or `--tag` at create time. `tum flip <slot>` toggles that utility's visibility from any host. Slots are the keyboard shortcut layer on top of the stash: you think "flip slot 3", not "find and show the logs pane".

**Adhoc utilities.** You do not need a `.util` file to borrow a command. `tum borrow -- htop` (or its synonym `tum borrow --run htop`) runs an *adhoc* pool utility: the command after the separator runs in a new managed pane with `src=adhoc` and no definition file. An explicit name before the separator (`tum borrow logs --run tail -F /var/log/syslog`) names it, so the adhoc pane can be re-borrowed by name later. `--run` is a readability alias for `--` — same adhoc form, one less Unix idiom to remember.

## 3. The state model

Every managed pane carries its metadata in tmux pane-scope user options, read through `tum_state_get` and wiped through `tum_state_wipe`. The field schema is the single source of truth (the `_TUM_STATE_FIELDS` array) and drives wiping, the bulk scan format, and the display string alike, so a field rename cannot silently desync them. The fields are:

| Field | Meaning |
|-------|---------|
| `util` | utility name |
| `host` | host pane id (empty when hidden) |
| `home` | home session, for owned utilities |
| `slot` | flip tag (any length); auto-assigned single-char (0-9, a-z) |
| `geometry` | captured pane geometry, restored on re-show |
| `src` | `defined` (`.util`) or `adhoc` (`--`/`--run`) |
| `layout` | namespace + group slot, e.g. `dev:` or `dev:grp3` |
| `session` | stash session name |
| `push` | LIFO push-stack marker |
| `exit` | exit policy (`close`/`keep`/`keep:failed`/`shell`/`shell:<cmd>`) |

`@tum-start` (creation time) is stamped at create and read per-pane by `tum ls` to compute the Age column; it is not part of the bulk-scan format.

Visibility is not a stored field — it is derived from physical location: a pane whose `host` is set is shown (it lives in the host window); a pane whose `host` is empty is hidden (it lives in a stash session). Bulk scanners read every field in one `list-panes -F` call into a tab-delimited record rather than re-querying per field, so a `close` or `save` over dozens of panes is a handful of tmux calls, not hundreds.

## 4. The command surface

tum has 23 commands (plus `help`), dispatched by shortest-unique-prefix (`tum b` → `borrow`, `tum fl` → `flip`). They group naturally into five families.

**Borrow and create** — getting a utility beside the host:

- **`tum borrow`** \[*util*|*layout*\] — attach a utility or layout beside the host, reusing a hidden instance bound to this host, a pool instance, or creating a new one. `--new` *name* forces a fresh instance (no reuse); `--`/`--run` *command* runs an adhoc utility; `--owned` binds the instance to this host (owned); `--tag`, `--set`, `--position` apply at create.
- **`tum adopt`** *[name]* \[**--others**\] \[**--hide**\] \[**-o** *path*\] — adopt the current pane (anonymous or named), or the window's other panes as a group (`--others`); `--hide` parks hidden; `-o` writes to a path.
- **`tum complete`** — idempotently ensure a utility is shown: hidden becomes shown, missing is created, shown is left alone.








**Visibility and position** — showing, hiding, and arranging:

- **`tum flip`** \[*match*...\] \[**--picker**\] \[**--group**\] — hide or show a thing by tag or utility name (slot-first resolution). `--picker` forces the popup; `--group` flips a layout namespace.
- **`tum toggle`** \[*util*\] \[**--run** *cmd*\] \[**--hidden**\] \[**--name** *n*\] — one-key side-pane: hide, show, or create. `--run`/`--hidden`/`--name` for ad-hoc.
- **`tum position`** *side* \[*name*...\] — reposition a shown borrowed pane to a new side; the process survives and its geometry is recaptured.
- **`tum swap`** \[*\[out\] in*\] — swap the focused utility (or a named outgoing) with a hidden one, preserving the outgoing's geometry and side. 0/1/2-arg model: no args picks from every hidden pane; one arg names the incoming; two args name the outgoing then the incoming.








**Lifecycle** — retagging, detaching, and closing:

- **`tum tag`** *ref* *newtag* — rename a pane's flip tag at runtime (globally unique); the process survives (no re-create).
- **`tum break`** — promote the shown borrowed pane to a standalone window; it is no longer managed.
- **`tum push`** / **`tum pop`** — detach the focused borrowed pane onto a LIFO stack, or reattach the top of the stack.
- **`tum close`** — close borrowed panes via a picker; `--all` closes every managed pane, `--orphans` reaps host-dead panes.








**Information** — inspecting the workspace:

- **`tum ls`** — list every utility pane across sessions with its state and type (`pool`/`owned`); `--color` colors output.
- **`tum check`** — list orphans (utilities whose host pane is dead); `--cleanup` re-homes them, `--dead` reaps exited panes.
- **`tum status`** — emit status-bar glyphs (a host shows the glyph when a utility is parked for it; a borrowed pane shows glyph + name; an orphan gets `!`).
- **`tum save`** — snapshot every managed pane as layout-format fragments (or JSON with `--json`).
- **`tum bindings`** — list every key binding to stdout (parsed from `tum-bindings.conf`); `--popup` wraps it in a read-only `display-popup`.








**Launchers and configuration**:

- **`tum config`** — list, get, or set persistent `@tum-*` options.
- **`tum help`** \[*cmd*\] — show a command's synopsis; bare `tum help` (or bare `tum`) prints the full command index.








## 5. The dispatcher

tum resolves commands with a small name-only trie: every registered command name is inserted, and a prefix dispatches to the unique command it matches. A prefix that matches several commands (`tum c` → check, close, complete, config) lists the candidates instead of guessing. Global options (`--position`, `--dry-run`, `--color`, `--picker`, `--popup-size`) are consumed only in leading position, then the remaining argv is handed to the command handler, which parses its own options. `--dry-run` prints every tmux command to stderr without executing, so any command can be dry-runned for inspection.

## 6. Adhoc commands: `--` and `--run`

The adhoc form is the shortcut for "run this command beside me, once, with no definition file". The separator ends tum's option parsing; everything after it is the command and its argv, passed verbatim to the new pane:

```
tum borrow --run htop                         # pool adhoc named 'htop'
tum borrow logs --run tail -F /var/log/syslog # pool adhoc named 'logs'
tum borrow --owned db --run bash -lc 'psql -h pg -U pg'  # owned adhoc named 'db'
```

`--run` and `--` are interchangeable — `--run` is the readable spelling. An adhoc pane is a first-class utility: it appears in `tum ls`, can be flipped by its name or slot, repositioned, and re-borrowed by name after it is hidden.

## 7. A typical session

You are in a tmux pane editing code. You borrow a log tailer beside it and bind it to slot `l`: `tum borrow logs --run tail -F /var/log/syslog --tag l`. It appears on the right. You press the `tum flip` binding (or run `tum flip l`) and it hides into the stash, process still running; press it again and it returns. You borrow `htop` (`tum borrow htop`), reposition it left (`tum position left`), then push it onto the stack (`tum push`) to focus on the editor and pop it back (`tum pop`) when you want it. When the host pane is closed, its utilities become orphans; `tum check` lists them and `tum check --cleanup` re-homes them (or `--dead` reaps exited panes). Throughout, nothing restarts — the stash holds the state, and the `@tum-*` options on each pane record who owns it, where it lives, and which slot brings it back.

## 8. Where to go next

- **Per-command usage**: `man tum-<cmd>` (or `tum <cmd> --help`), and the command index with `tum` (no arguments).
- **The spec**: `docs/requirements.md` — the definitions format, the chooser contract, the keymap, the state model, written to match the code exactly.
- **The why**: `docs/design-rationale.md` — the reasoning behind pane-scope state, the stash, owned vs. pool, the LIFO stack.
- **The build**: `docs/implementation.md` + `docs/architecture.md` — where the code lives, how it talks to tmux, the block-level structure, and how the test suite is organized.
- **The build history**: `docs/historical/` — the roadmaps that got us here.
