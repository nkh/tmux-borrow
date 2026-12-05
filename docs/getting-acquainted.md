# Getting Acquainted with tum

This is the long-form guide. The README and `GETTING_STARTED.md` get you running in five minutes; this one stays around for the questions that come up on the second day, when you actually want to *use* the thing instead of just installing it. It walks through every command, explains the idea behind each one, and shows the use cases the command was built for. Read it top to bottom the first time; after that, jump to the command you need.

## The one-paragraph idea

tum is a thin layer over tmux that treats your editor's host pane and the "borrowed" utilities around it (a log tailer, a REPL, a test runner, a shell) as a managed set. tmux already lets you split a window into panes; tum's job is to remember which panes are utilities, give each one a short handle so you can hide and bring it back without retyping its name, and park the hidden ones in a side session so they keep running. You stop writing `split-window` recipes and start writing `tum borrow logs` and `tum flip 2`.

## The mental model

Four words carry the whole design. A **host** pane is the pane you are working in — usually your editor. A **utility** (sometimes "borrowed pane") is any other pane tum manages: it has a name, a slot, and a recorded size. A **tag** (also called a slot) lets you refer to a utility by typing `tum flip logs` instead of its full name. tum hands out single-character tags automatically (`1`, `2`, `3`, …, then `a`, `b`, …), but a tag can be any length — `--tag logs` at create time or `tum tag <ref> logs` at runtime sets a word-length tag, and you can pin one with `slot: logs` in the definition. The **parking session** (default name `tum-hidden`) is an invisible tmux session where hidden utilities wait; they keep running there, so when you flip one back it has not lost its place.

Every managed pane carries its state in tmux pane-scope options named `@tum-<field>`: `util`, `host`, `home`, `slot`, `geometry`, `src`, `layout`, `session`, `push`, `position`, `exit`. You can see them with `tmux show-options -t <pane> -g | grep @tum`. tum never stores state in the pane title or in a separate file — the pane *is* the record, so closing the pane cleans up automatically.

There is one more distinction worth knowing now: a **pool** utility has no home (it can be borrowed by any host), while an **owned** utility is tied to one host pane (`tum borrow --owned --new top` makes an owned `top` that only that host can reuse). Owned is for per-project utilities; pool is for shared things like a generic shell.

## Definitions: `.util` and `.layout` files

Before the commands, the input format. tum reads plain-text definition files from `$XDG_CONFIG_HOME/tum/` (or `~/.config/tum/`, or `~/.tum/`). A `.util` file describes one utility. A `.layout` file describes a group that gets borrowed together.

A minimal `.util`:

```
command: tail
args: -n 200 -f /var/log/syslog
slot: 1
```

The special keys are `command`, `args`, `cwd`, `slot`, `input`, `use-process-env`, `layout_id`, `focus`, and `exit`. Every other line in a `.util` is an **environment variable** for the utility — `FOO: bar` sets `FOO` to `bar` in the pane. This is how you give a utility a config without a wrapper script.

The `input:` key prompts you for a value at borrow time and substitutes it into `{{name}}` placeholders. A log-tailer that needs a file path:

```
command: tail
args: -n 200 -f {{file}}
cwd: {{dir}}
input: dir
input: file
```

When you `tum borrow log-tail`, tum prints `dir:` and `file:` to stderr, reads your answers from stdin, and substitutes them into the command, args, and cwd per-token (so a quoted `{{file}}` whose value has spaces stays one argument).

The `exit:` key controls what happens when the utility's own command exits. `close` (the default) lets tmux destroy the pane. `keep` turns on remain-on-exit so the pane sticks around after the command exits (useful for a build that finishes and you want to read its output). `keep:failed` is like `keep` but `tum check --dead` will reap it only if it exited cleanly (status 0); a non-zero exit is preserved so you can see the failure. `shell` appends `; exec $SHELL` so a shell takes over when the command exits (no dead pane). `shell:cmd` runs `cmd` instead of the shell. The policy is stamped on `@tum-exit` and honored by `cleanup` and `ls` (which labels a dead keep pane `dead`).

A `.layout` file groups members that borrow together:

```
layout_id: dev
focus: editor
editor: anchor=host, side=right, size=60%
term:   anchor=host, side=bottom, size=20%
logs:   anchor=term, side=bottom, size=30%
```

`tum borrow dev` splits the host window into editor (right of host), term (below host), and logs (below term), each anchored to the host or an earlier member. Member attributes are comma-separated: `anchor=` (host or a member name), `side=` (right/left/top/bottom), `size=` (a percentage or cell count). Two extra attrs: `command=<cmd>` makes the member ad-hoc (runs the command verbatim with no `.util` file), and `reuse=yes` brings a hidden instance of the member's utility into the group instead of spawning a duplicate.

## Bringing utilities in

### `tum borrow`

`tum borrow <name>` is the everyday verb. It resolves the name: if a hidden instance of that utility is already parked for this host, it shows it (no new pane); if one is shown here already, it is a no-op; otherwise it creates a fresh pane beside the host. So `tum borrow top` twice in a row gives you one `top`, not two. This is the core reuse behavior — borrow is idempotent for a given host.

Flags: `--new` forces a fresh instance (no reuse); `--owned` binds it to this host (owned). `--tag <slot>` / `--slot <slot>` requests a specific tag (any length; globally unique — if it is taken, **tum borrow** errors instead of silently assigning a different one). A `.util` file's `slot:` default, by contrast, auto-assigns on conflict. `--set key=value` overrides a definition key for this invocation (`tum borrow broken --set command=sleep --set args=1000`). `--position <side>` puts the pane on a specific side. `-f <file>` / `--profile <file>` loads a `.util`/`.layout` by path. A bare path (`tum borrow ./my.util`) auto-loads and the utility name becomes the basename.

`--` or `--run` makes it ad-hoc: `tum borrow -- htop` runs `htop` as a one-off managed pane named `htop` (the command's basename). Useful when you do not want to write a `.util` for a quick tool.

Use cases: a `logs` utility you flip in and out all day; a per-project REPL (`tum borrow --owned --new repl` so it is owned and only this host reuses it); a one-shot `tmux borrow -- watch make` you do not need to define.

### `tum borrow --new <name>` — a fresh instance

`--new` skips the reuse step: `tum borrow --new repl` always creates a fresh `repl` pane, even if a hidden one is parked for this host. Pair it with `--owned` (`tum borrow --owned --new repl`) to bind the fresh instance to this host, so only this host can flip it back — a per-project REPL, a project-specific test watcher. (`tum borrow --run <name>`, where `<name>` is a *defined* utility, is a shorthand for the same fresh-named-instance path; `--run <cmd>` / `-- <cmd>` with a command is the ad-hoc form above.)

### `tum complete`

`tum complete <name>` is idempotent ensure-visible: if the utility is shown here, do nothing; if it is hidden, show it; if it does not exist, create it. It differs from `borrow` in that it never rearranges already-shown members and rejects `--session`. Use it in bindings where you want "make sure X is visible" to be a no-op when it already is, instead of a possible reorder.

### `tum adopt`

`tum adopt [name]` adopts the current pane as a managed utility (the inverse of writing a `.util`). With no name, it is anonymous (`util = adopt-<pane-id>`, `src = adopted-anon`). With a name, it captures the pane's command, args, cwd, and exported environment (from `/proc/<pid>/cmdline`, `/proc/<pid>/cwd`, `/proc/<pid>/environ`) and writes a `<name>.util` file so you can re-borrow it later. `tum adopt --window` adopts every *other* pane in the current window as a managed group (each gets `util = adopt-<pane-id>`, a slot, and a shared layout id).

Use cases: you have a pane running something complicated you set up by hand and you want tum to manage it from now on; you want to capture a running process's invocation as a reusable `.util`.

## Hiding and showing

### `tum flip`

`tum flip [target]` is the toggle. With no argument, it is context-aware: if a utility is shown here, hide it; if none is shown, show a hidden one (a chooser if several). With a slot (`tum flip 3`), it toggles that slot's bound pane — shown becomes hidden, hidden becomes shown. With a name or `namespace:util` (`tum flip dev:top`), it toggles that named pane wherever it is. With a group slot, it toggles every member of the group at once.

When a pane is hidden, tum captures its current size into `geometry`, moves it to the parking session, and clears `host`. When it comes back, tum rejoins it beside the host on the side it was on (or the side set by `tum position`) and restores the captured size. This is the round-trip that makes flipping feel stateless: you flip `logs` away, do something else, flip `logs` back, and it is the same pane, same size, same scrollback.

Use cases: a `logs` you check between edits; a REPL you bring up only when you need to evaluate something; flipping a whole layout group (`dev:editor`, `dev:term`, `dev:logs`) out of the way to focus on the host.

### `tum toggle`

`tum toggle [name]` is a different mechanism for a different need: a per-host single side-pane that hide/shows with one key, created on first use. Each host gets its own `tum-toggle-<host>` parking session. The first `tum toggle bash` creates a bash pane beside the host; later `tum toggle` (no name) hides it if shown, shows it if hidden. It is the "one-key terminal" feature: bind `Tab` to `tum toggle` and you have a drop-down shell per window. `tum toggle` and `tum flip` are deliberately separate — flip works on the shared stash and multi-slot/name/group targets; toggle owns its single slot per host.

### `tum push` / `tum pop`

`tum push` detaches the current target onto a LIFO stack (a pane can be pushed once; it gets a sequence number). `tum pop` attaches the highest-pushed pane to the current host and restores its geometry. Unlike flip, push does not care about slots — it is a stack of "get this out of my way for a minute." Use it when you want to temporarily stash a pane and bring back the most-recently-stashed one regardless of name, like a clipboard for panes.

## Rearranging

### `tum position`

`tum position <right|left|top|bottom> [target...]` repositions a shown pane beside its host on a new side. With no target, it moves the focused/target utility. With names, it repositions each. The chosen side is recorded in `@tum-position` (sticky), so future flips restore it on that side. The geometry is captured before the move and restored after, so the pane keeps its size.

Use cases: you borrowed `logs` on the right but now want it on the bottom to get more vertical space; you want a layout where the REPL is always on the left.

### `tum break`

`tum break` promotes the shown borrowed pane into a standalone tmux window (`break-pane`), wipes its tum state, and leaves it as a plain window. Use it when a utility has grown into something you want to keep around as its own window (a long-running server, a debugger you will stare at for an hour) and you want it out of tum's management.

## Inspecting

### `tum ls`

`tum ls` lists every managed pane across all sessions, in a table: Utility, Layout, Host, Home, Type (pool/owned), Slot, Geom, Age, Pane, Pid, State, and (when more than one session is in play) Session. Pid is the running process's pid; `--full` adds a Command column with the running command + args (read from `/proc/<pid>/cmdline`). State is `shown`, `hidden`, `pushed`, `orphan` (host dead), or `dead` (a keep pane whose command has exited). `--color` colors the state column (green=shown, yellow=hidden, red=orphan, cyan=pushed), honoring `NO_COLOR`; `--popup`/`-p` floats the table in a tpick popup; `--status` prints a compact glyph view (`§` shown, `÷` hidden, `↧` pushed, `!§` orphan, `†` dead). One or more REGEX args filter rows whose Utility or Layout matches any regex (OR-ed). Lines are truncated to `$COLUMNS` when that is set.

### `tum status`

`tum status [pane|--bar]` is the single-pane glyph for a status line. For a managed pane it prints `§ <util>` (with a leading `!` if the pane is shown but its host is dead — an orphan). For a host pane it prints the host glyph (default `÷`) only if a hidden utility is parked for it (a reminder something is available to flip back); a shown utility beside you does not trigger the glyph. `--bar` prints an aggregate `§ <live>/<orphan>/<detached>` count. Glyphs are configurable via `@tum-host-glyph` and `@tum-borrowed-glyph`.

### `tum check`

`tum check` lists orphans — managed panes whose host pane is dead — and exits non-zero if any are found. It is read-only. Use it (or bind it) to notice when a window closed but its utilities survived in the stash.

## Removing

### `tum close`

`tum close` closes borrowed panes. Bare, it opens a tpick picker over every managed pane. With a name or glob (`tum close logs`, `tum close dev:*`) it closes matching panes. `--multi`/`-m` opens a multi-select tpick. `--all --yes` closes every managed pane without prompting. `--orphans` closes host-dead panes (the write side of `check`). `--session X` filters to a stash session. It rejects `--session toggle` (ambiguous with the `tum-toggle-*` lots).

### `tum check`

`tum check` lists orphans (utilities whose host pane is dead); exit 0 clean, 1 if any. `--cleanup` re-homes an orphan into the parking session (host cleared, util preserved — it becomes reusable). `--dead` reaps dead panes, gated by the exit policy: `keep` is never reaped (it persists on purpose), `keep:failed` is reaped only on a clean exit (status 0), `close`/`shell` are reaped. This is where `keep:failed` earns its keep: a failed build pane is preserved for inspection, a successful one is cleaned up. (The old `tum cleanup` was removed in MERGE-1; its `--orphans`/`--hidden`/`--all` did not survive — use `tum close` to remove hidden utilities.)

## Snapshots

### `tum save`

`tum save [--json] [-o <file>]` snapshots every managed pane's record (session, pane, util, namespace, command, visible, host, slot, geometry, src). Default output is layout-format fragments you can paste into a `.layout`; `--json` is a compact JSON array. This is export-only — it records the panes, it does not record their window arrangement.

### `tum save --window` / `tum restore`

`tum save --window [-o <file>]` snapshots the *current window's pane tree* using the V2 nested-tree reconstruction: it reads every pane's coordinates, rebuilds the split tree by recursive guillotine bisection (a tmux layout is always a sequence of edge-to-edge splits, so the final rectangles can be re-bisected), and writes a JSON with the tree plus each pane's `@tum-*` state. `tum restore <file>` rebuilds that tree in a fresh session — splitting panes back into the same arrangement and stamping the recorded state so the restored utilities are managed again. This is the round-trip `tum save` (without `--window`) could not do: it captures the spatial arrangement, not just the pane records.

Both commands use the native tree engine (`lib/tree.sh` in Bash, the `_tree_*` subs in `bin/tum.pl`; #51 replaced the former Python `scripts/tum-tree.py`). The algorithm is proven by `scripts/nested-tree-v2-fuzz.py`, which runs 200+ random trees through build → reconstruct → compare and passes. Use cases: save a dev layout on your work machine and restore it on your laptop; checkpoint a complicated arrangement before reorganizing so you can get back.

## Configuration and discovery

### `tum config`

`tum config [key [value]]` lists, gets, or sets the `@tum-*` global options. Bare (or `--list`) lists every `@tum-*` option as `key<TAB>value`. One arg gets one value; two args sets it. Known keys: `popup-size`, `default-position`, `completion`, `picker`, `chooser`, `host-glyph`, `borrowed-glyph`, `hidden-session`. Unknown `@tum-*` keys are allowed too.

### `tum bindings`

`tum bindings` prints every key binding to stdout (read-only, parsed from `tum-bindings.conf`) — a summary of what every key does. `--popup` (or `-p`) wraps the same text in a read-only `display-popup` you dismiss with a key. It never runs anything. The TSV (`scripts/tum-bindings.tsv`) is the pickable-list source; `make bindings` regenerates `tum-bindings.conf` from it.

### `tum tag`

`tum tag <ref> <newtag>` renames a pane's flip tag. *ref* finds the pane (its current tag or utility name); *newtag* is the new, globally-unique tag. One arg retags the focused pane. Use it to give a pane a memorable tag after the fact (`tum tag logs 9`).

## The selection tool: tpick

When tum needs you to pick one item from a list (which hidden instance to show, which pane to close, which command to run), it uses **tpick**. tpick is configurable: set the `TPICK` environment variable or the `@tum-picker` tmux option to point at your preferred picker binary (tpick itself, fzf wrapped to the tpick contract, anything that reads an items file and prints selections). If tpick is **not configured**, tum falls back to its own internal numbered-list picker (it prints `1) foo`, `2) bar`, … to stderr and reads your number from stdin). If tpick **is configured but the binary is not on PATH**, tum prints an error and stops — it does not silently fall back, because you asked for a specific tool and it is not there.

There is also `@tum-chooser`, a legacy contract for a different picker script (`$script prompt items out`); if set, it wins over tpick. Most users will just use tpick.

## The keymap

The shipped keymap (in `tum-bindings.conf`, generated by `scripts/gen-bindings.sh`) gives you `<prefix> t` to enter the `tum-root` table, then one-key verbs:

| key | action |
| --- | --- |
| `H <slot>` | flip a slot (`H` enters the flip table; in the prefix table too) |
| `t` | enter the tum-root table |
| `b` | borrow (popup) |
| `B` | borrow ad-hoc: `tum borrow --run` (popup) |
| `x` | close (picker) |
| `p` / `P` | push / pop |
| `i` / `I` | adopt (anonymous / named) |
| `?` | bindings (read-only popup) |
| `Tab` | toggle |
| `C-r` / `C-l` / `C-t` / `C-b` | position right / left / top / bottom |
| `k` | break |
| `X` | check --cleanup (re-home orphans) |

Each leaf fires its `tum` command and returns to the root table so you can chain. `H` enters the flip table (then a slot key `0`-`9`/`a`-`z`, or `Enter` for the context-aware flip). To remap, edit `scripts/tum-bindings.tsv` (the pickable list `tum bindings` shows) and `scripts/gen-bindings.sh` (the full keymap), then run `make bindings`.

## A worked session

You are starting work on a service. You want an editor, a log tailer, a test watcher, and a REPL, and you want to flip the tailer and watcher out of the way when you focus on code.

1. Write `~/.config/tum/logs.util`: `command: tail` / `args: -n 200 -f /var/log/service.log` / `slot: 1`.
2. Write `~/.config/tum/test.util`: `command: make` / `args: watch-test` / `slot: 2` / `exit: keep:failed` (so a failing test run sticks around for you to read, a passing one can be cleaned).
3. Write `~/.config/tum/repl.util`: `command: python3` / `slot: 3`.
4. In your editor's tmux window: `tum borrow logs`, `tum borrow test`, `tum borrow repl`. You now have four panes; logs is slot 1, test is 2, repl is 3.
5. While coding, `tum flip 1` hides logs, `tum flip 1` brings it back. `tum flip 2` to stash the watcher when it gets noisy.
6. A test run failed — the pane is still there (keep:failed), labeled `dead` in `tum ls`. Read it. When done, `tum check --dead` reaps it (the clean-exit ones go; the failed one stayed until you cleaned).
7. End of day: `tum save --window -o dev-arrangement.json`. Tomorrow on the laptop: `tum restore dev-arrangement.json` and the layout is back.








That is the whole loop: define once, borrow by name, flip by slot, clean up by policy, snapshot the arrangement. Everything else in tum serves one of those steps.

## Where to look next

- `man/tum.1` and the per-command `tum-<cmd>.1` pages — the reference.
- `man/tum-formats.5` — the `.util`/`.layout` format and the exit policy.
- `man/tum-keymap.5` — the keymap scheme.
- `GETTING_STARTED.md` — the five-minute install.
- `docs/design-overview.md` — the why behind the model.
