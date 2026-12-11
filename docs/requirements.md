# tum — Requirements

> **This is the canonical spec.** It describes what tum does, exactly as the current code (`bin/tum` / `bin/tum.pl`, version 0.9.0) implements it. It is the document the implementation is measured against; where an earlier spec (`docs/historical/tmux-borrow-requirements.md`) disagrees, this one is authoritative. For *how* the code is structured, see `docs/architecture.md`; for *why* the design is what it is, see `docs/design-rationale.md`.

---

## 1. Product overview

### Problem

Power users keep file managers, log followers, REPLs, database consoles, monitors, and debuggers running inside tmux. They want to move an already-running utility into the window where they are working, hide it out of the way, bring it back, and close it — all with single keys — without restarting the process and losing its state. They want to assemble groups of utilities into named layouts, hand a utility off to another session and back, adopt any existing pane as a temporary utility, save and restore recurring arrangements, and start utilities with a saved configuration.

### Goal

A small orchestration layer over tmux that keeps all dynamic state in tmux pane-scope user options (`@tum-*`), borrows utilities and layouts into any host pane, toggles them in and out with slot-key shortcuts, closes them by destroying the pane, and composes working sets with push/pop, adopt, and a pluggable chooser.

### Non-goals

- Reimplement tmux navigation, zoom, resizing, splitting, or session management.
- Display one pane in multiple windows simultaneously.
- General-purpose process checkpointing or migration.
- Manage ordinary panes as utilities unless explicitly adopted.








---

## 2. The command surface

tum has **26 registered commands** plus `help` and the `clean-up` alias (28 surface tokens), dispatched by shortest-unique-prefix (`tum b` → `borrow`, `tum fl` → `flip`). A prefix that matches several commands lists the candidates instead of guessing. The registered commands:

`adopt bindings borrow break cheatsheet check cleanup close command complete config flip ls new pop popup position push restore run save status swap tag toggle` (+ `help`, + `clean-up` → `cleanup`).

### Borrow and create

- **`tum borrow`** *[util|layout]* — attach a utility or layout beside the host, reusing a hidden instance bound to this host, a pool instance, or creating a new one. `--`/`--run` *command* runs an adhoc utility; `tum borrow --run <name>` (a defined utility) creates a fresh named instance (no reuse — the replacement for the removed `--fresh`/`--new`/`--__fresh`, MERGE-3); `--owned` binds the instance to this host; `--bg`/`--background` creates it hidden (parked); `--name N` names an adhoc; `--tag`/`--slot`, `--set key=value`, `--position`, `-f`/`--profile` apply at create. FEAT-3: the name lookup searches the config dir, then the data dir (`$(DATADIR)/layouts`, `$(DATADIR)/utils`, installed by `make install`), then `examples/` — so `tum borrow dev` works on a clean install.
- **`tum install`** *file* `[--type layout|util]` — copy a `.layout`/`.util` into the data dir (FEAT-3); `--type` auto-detected from the extension.
- **`tum list`** `[--type layout|util]` — list layouts + utils installed under the data dir (FEAT-3; distinct from `tum ls`).
- **`tum remove`** *name* `[--type layout|util]` — remove an installed layout/util by name (FEAT-3; `--type` disambiguates a name that is both).
- **`tum adopt`** *[name]* \[**--others**|**--window**\] \[**--hide**\] \[**-o** *path*\] — adopt the current pane (anonymous or named), or the window's other panes as a group (`--others`); `--hide` parks adopted panes hidden; `-o` writes to a path.
- **`tum complete`** *[util]* — idempotently ensure a utility is shown: hidden becomes shown, missing is created, shown is left alone.








### Visibility and position

- **`tum flip`** *[slot|name|path]* — with a slot: toggle the slot's bound pane globally (slots are globally unique; shown → hide, hidden → show; a pane owned by another host is denied). With a name: single match → toggle; multi-match → a picker showing the full `ls` row. With a file path (`./dev.layout`, `/abs/x.util`, `~/x/dev.layout`): borrow it then flip (BUG-2); a layout name with or without suffix is the same (`flip dev` == `flip dev.layout`). A multi-pane layout flipped without `--group` opens a picker over every pane of that layout (BUG-2; was an error). With no target: context-aware — hide the focused borrowed pane, or show a hidden reusable one (chooser if several). One `tum flip` opens at most one picker; cancelling it (Esc) stops — no second picker, no pane changed (PICK-4). Run `tum flip` inside a borrowed pane and it hides that utility and leaves focus on the host (the host shell is untouched); the hidden picker lists every flippable utility including one just hid; Esc is a strict no-op; a pane flipped back returns to its original position (PICK-5).
- **`tum toggle`** *[name]* — one-key side-pane: hide a shown thing, show a hidden one, or create a bash side-pane (or the named utility). Owns a per-host `tum-toggle-<host>` lot, separate from the shared pool. `-n`/`--new`, `-P`/`--picker`, `--run`/`--`, `--bg`/`--hidden`, `--name` (ad-hoc).
- **`tum position`** *side* *[name...]* — reposition a shown borrowed pane to a new side; the process survives, keeps its current size across the move (sized `join-pane -l`, no 50/50 flash), and its geometry is recaptured.
- **`tum swap`** *[[out] in]* — swap the focused utility (or a named outgoing) with a hidden one, preserving the outgoing's geometry and side. 0-arg: outgoing = focused, incoming = pick from every hidden pane. 1-arg: outgoing = focused, incoming = that name/slot. 2-arg: outgoing = `<out>` (a shown managed pane), incoming = `<in>`.








### Lifecycle

- **`tum tag`** *ref* *newtag* — rename a pane's flip tag at runtime (globally unique); the process survives (no re-create). One-arg `tum tag <newtag>` resolves the target in order: focused borrowed pane, then a single hidden reusable utility, then a picker over the hidden set, else error (BUG-1).
- **`tum break`** — promote the shown borrowed pane to a standalone window; it is no longer managed.
- **`tum push`** / **`tum pop`** — detach the focused borrowed pane onto a LIFO stack (non-contiguous sequence numbers, since panes may be closed between pushes), or reattach the top to the current host at its recorded geometry via a sized join (clamped to the minimum pane floor; a changed window is followed like flip's show side).
- **`tum flip`** gains **--strict** (force the recorded geometry on show, clamped) and **--interactive** (the placement controller: replays the hidden pane's captured content under the banner, resize with hjkl/HJKL, cycle the side with o/i/u/d, place on Enter with focus, cancel restores); **`tum borrow`** gains **-i/--interactive** (formerly `--preview`). Shows join at the policy-chosen size in one `join-pane` — no appear-then-resize flash, no neighbor-squashing resize. Policy: window unchanged → restore the exact placement; changed → follow (fair share of the anchor region). Override ladder (strongest first): `tum flip --strict` > the .util's `restore-policy: restore|follow` (pane-scope `@tum-restorepolicy`) > server option `@tum-restore-policy` = `auto|restore|follow` (default `auto`) > the auto unchanged-window rule.
- **`tum close`** *[name...]`[--all|--orphans|--multi]* — close borrowed panes via a picker; `--all` closes every managed pane, `--orphans` reaps host-dead panes. Bare close == `--multi`.
- **`tum check`** `[--cleanup|--dead]` — list orphans (utilities whose host pane is dead); exit 0 clean / 1 orphans. `--cleanup` re-homes orphans to the hidden session; `--dead` reaps exited panes (honoring the exit policy; `keep` never reaped, `keep:failed` only on a clean exit). `tum cleanup` is gone; `--hidden` is gone (MERGE-1).








### Information

- **`tum ls`** `[--color[=when]|--popup|-p|--status|--full] [REGEX...]` — list every utility pane across sessions. Columns: `Utility [Session] Layout Host Home Type Slot Geom Age Pane Pid State` (Session shown only when >1 session is in use; Age from `@tum-start`; Pane is the utility pane's own id; Pid is the running process's pid). When no panes are managed, prints `(no managed panes)` and no header. `--color` colors output; `--popup`/`-p` floats the table; `--status` prints a compact glyph view (`§`/`÷`/`↧`/`!§`/`†`); `--full` adds a Command column with the running command + args (from `/proc/<pid>/cmdline`). One or more REGEX args filter rows whose Utility or Layout matches any regex (OR-ed). `-u` is removed (it duplicated `-p`).
- **`tum status`** *[pane|--bar]* — emit status-bar glyphs (a host shows the glyph when a utility is parked for it; a borrowed pane shows glyph + name; an orphan gets `!`). `--bar` emits an aggregate bar.
- **`tum save`** *[-o file]* `[--json]* — snapshot every managed pane as layout-format fragments, or JSON with `--json`.
- **`tum select`** *[slot|regex]* `[--picker]` — switch focus to a managed pane (FEAT-1). A number is the tum slot (exact, all sessions); a non-number is a regex on the utility full name (one match selects, several open a picker, none errors). No arg / `--picker` opens a picker over the current window's panes.
- **`tum restore`** *file* — restore a saved window tree.








### Launchers and configuration

- **`tum config`** *[key [value]|--schema|--load|--init]* — the schema view (KEY/VALUE/DEFAULT/STATUS table) when bare; get/set a `@tum-*` option; set also persists to `$XDG_CONFIG_HOME/tum/config`. `--load` re-reads the file; `--init` writes a commented default.
- **`tum bindings`** `[--popup|-p]` — list every key binding to stdout (read-only, from `tum-bindings.conf`); `--popup` wraps it in a read-only display-popup. It never runs anything. `--list` is a deprecated alias for the default.
- **`tum complete`** — (see Borrow and create) the runtime ensure-visible command, distinct from shell completion.
- **`tum help`** *[cmd]* — show a command's synopsis; bare `tum help` (or bare `tum`) prints the full command index.








---

## 3. The state model

All dynamic per-pane state lives in tmux pane-scope user options, one `@tum-<field>` option per field. **No external database is used.** The field list (`_TUM_STATE_FIELDS`) is the single source of truth driving the wipe, the bulk scan format, and the reconstructed display string.

| Field | Meaning |
| --- | --- |
| `util` | utility name (from the `.util` file, or `adhoc`/`adopted-*`) |
| `host` | host pane id this utility is bound to (empty when hidden/pooled) |
| `home` | home host for owned utilities (`tum borrow --owned`/`--new`); empty for pool |
| `slot` | flip tag (any length) |
| `geometry` | saved pane geometry (WxH cells), restored on show |
| `geompct` | the pane's share of the window at capture (Wp x Hp percent) |
| `windims` | window size at capture; unchanged-vs-changed drives the restore/follow policy |
| `anchor` | pane id the utility is joined beside (its split parent); shows rejoin beside it |
| `restorepolicy` | per-utility show policy (`restore`/`follow`), stamped from the .util's `restore-policy:` field |
| `src` | origin: `defined`, `adhoc`, `adopted-*`, … |
| `layout` | layout group + slot this pane is a member of (`gid:gs`) |
| `session` | stash session name (the hidden session, or a per-host toggle lot) |
| `push` | push/pop stack sequence |
| `position` | side (`right`/`left`/`top`/`bottom`) the pane was shown on |
| `exit` | exit policy (`close`/`keep`/`keep:failed`/`shell`/`shell:<cmd>`) |

`@tum-start` (creation time, Unix seconds) is stamped at create and read per-pane by `tum ls` to compute the Age column; it is not part of the bulk-scan format.

**Visibility is derived, not stored:** a pane whose `host` is set is shown; a pane whose `host` is empty is hidden. `@tum-managed 1` marks a stash session window. The pane title is never used to store state (curses apps overwrite it).

**Bulk scan invariant.** `tum ls`/`check`/`flip`/`swap`/`tag`/`push`/`pop` read every field for every pane in one `tmux list-panes -a -F` pass (tab-delimited), never per-pane.

---

## 4. Definitions format (`.util` / `.layout`)

Plain-text, flat `key:value`, parsed by one read loop (no sections, no hierarchy). Loaded from `$XDG_CONFIG_HOME/tum/`, `~/.config/tum/`, `~/.tum/`, then the bundled `examples/`. The filename (minus extension) is the name.

### `.util` special keys

| Key | Meaning |
| --- | --- |
| `command` | the command to run (required) |
| `args` | arguments (shell-tokenized; `{{placeholder}}` substituted per-token) |
| `cwd` | working directory (`{{placeholder}}` substituted) |
| `slot` | default flip tag (any length); auto-assigned on conflict (globally unique) |
| `input` | `<name> [default=<v>] [choices=<a,b>]` — may repeat; prompted at create via `tprompt` |
| `use-process-env` | if set, the live environment overrides the file's env defaults |
| `exit` | exit policy (see §6); overrides the global `@tum-exit` default |

Every non-special `key:value` line is an environment variable (no `env` prefix, no comma-separated array).

### `.layout` special keys + members

| Key | Meaning |
| --- | --- |
| `layout_id` | the layout's group id (stamped on every member's `layout` as `<id>:` or `<id>:<slot>`) |
| `focus` | the member to focus after borrow |
| `reuse=yes` | reuse a hidden instance instead of a duplicate (per-member) |
| `command=<cmd>` | a member that is a raw command, not a `.util` file |

Members are top-level lines (a name, or `name:slot`, or `ns:name`), not a `members:` wrapper. Borrowing a layout borrows every member; members anchor to the host or to each other; group flip-flop toggles every member of a group.

---

## 5. The chooser / picker contract

Three tiers, in order:

1. **`@tum-chooser`** (default `tum-chooser` on PATH) — an external script that reads `key<TAB>display` items on stdin and writes the selected whole line(s) to stdout; exits 0 on selection, non-zero on cancel. `scripts/tum-chooser` (fzf) is the reference. If `@tum-chooser` is explicitly set but not found, that is an error.
2. **`@tum-picker` / `tpick`** — a popup picker; auto-defaulted to the `tpick` binary on PATH when `TUM_NO_TPICK` is unset.
3. **Internal numbered-list fallback** — read from stdin; used when neither is configured. Returns field 1 of the selected line (before any tab), so items may carry a display label (`pane\tlabel`).








Each picker shows its own verb as the prompt — there is no shared prompt string. `flip` → `flip: pick a pane`; `tag` → `tag: pick a pane to retag to '<tag>'`; `break`/`push`/`position` → `<verb>: pick a pane`; `close` → `close: mark panes to close`; `borrow` → `borrow <name>: pick an instance`; `swap` → `swap: pick an instance`; `complete` → `complete: pick a utility`; `command` → `command: pick a command`. (PICK-1: the old shared `flip/close` title is gone.)

Every picker that acts on a pane renders its items as a full `tum ls` row (Utility, Layout, Host, Home, Type, Slot, Geom, Age, Pane, State) via ONE shared formatter — `_tum_ls_row_from_rec` (bash) / `ls_row` (perl) — that `tum ls` itself calls, so a picker item and an `ls` row can never drift apart. The pane id is the hidden key the picker returns; what you see is the aligned ls row. (PICK-2: the old thin `util (state)` / `util (state, slot)` labels are gone, and the perl close picker no longer drops the layout namespace.)

`@tum-popup` floats the chooser in a `display-popup`. Commands that need a chooser fall back to the numbered list when none is available; no command carries an `--interactive` flag.

---

## 6. Exit policy

Each utility has an exit policy (`@tum-exit` pane option, or the `exit:` key in the `.util` file, or the global `@tum-exit` default). The policy controls what happens when the utility's command exits:

| Policy | Behavior |
| --- | --- |
| `close` | the pane closes (default) |
| `keep` | `remain-on-exit on`; the pane persists on purpose, never auto-reaped |
| `keep:failed` | `remain-on-exit on`; reaped by `cleanup --dead` only on a clean exit (`#{pane_dead_status} == 0`) |
| `shell` | on exit, drops into a shell (`shell:` wrapping) |
| `shell:<cmd>` | on exit, runs `<cmd>` in a shell |

---

## 7. Global options and exit codes

Leading global options (consumed before the command token):

| Option | Meaning |
| --- | --- |
| `--position`/`--side` *side* | side for the create (`right`/`left`/`top`/`bottom`) |
| `--dry-run` | print every tmux command to stderr without executing (reads still run) |
| `--color[=mode]` | `always`/`auto`/`never` (bare `--color` = `always`; `auto` = no `NO_COLOR` + stdout is a tty) |
| `--picker` | use the picker |
| `--no-popup` | do not float the chooser |
| `--popup-size` *WxH* | popup size |
| `--session` *name* | (close only) target a named parking session |
| `-v`/`--verbose` | narrate; forces result printing at a tty; also prints action-command confirmations (see below) |
| `--json` | structured output (`{"pane":"<id>"}` for result emits) |

Action commands are **silent on a terminal unless `-v`** (or `@tum-verbose`): `close` (`closed N pane(s)`), `cleanup` (`cleaned up N pane(s)`), `config` *set* (`tum config: @tum-…=… (live; saved to …)`), `save --window -o` (`saved window … -> …`, stderr), and `adopt --others` (`adopted N pane(s) as group slot …`, stderr) print their confirmation only with `-v`. Commands whose job is to show output (`ls`, `status`, `bindings`, `help`, `config` *get*, `check`) and interactive commands (`run`, any picker) are unchanged.

`@tum-color` (config) sets the default color mode; a `--color` flag overrides it. `@tum-common-commands` filters the `tum`/`tum help` command index to a visible subset (`--all-commands` shows the full set).

**Exit codes:** 0 success; 1 a soft failure (cancelled, nothing to do, not found, input prompting failed); 2 a usage/validation error (unknown command, ambiguous prefix, bad option, missing required value). `tum check` exits non-zero when orphans are found.

---

## 8. The keymap

`scripts/tum-bindings.tsv` is the source of truth (table, group, key, desc, command). `scripts/gen-bindings.sh` regenerates `scripts/tum-bindings.conf` (the sourced keymap) from it via `make bindings`; the `.conf` header says "do not edit by hand." Every binding shells out to the same `tum` commands scripts use, so the keymap and the CLI cannot drift. `<prefix> B` opens the bindings picker; `<prefix> ?` (or `tum bindings`) opens the read-only binding list.

---

## 9. Configuration

Global `@tum-*` tmux options (read by the runtime; `tum config` shows the schema with VALUE/DEFAULT/STATUS):

| Key | Default | Status |
| --- | --- | --- |
| `popup` | `on` | honored |
| `popup-size` | `(tpick default)` | honored |
| `picker` | `(tpick auto)` | honored |
| `chooser` | `(unset: internal)` | honored |
| `host-glyph` | `(tum default)` | honored |
| `borrowed-glyph` | `(tum default)` | honored |
| `default-position` | `right` | no-op (positional, not yet wired) |
| `completion` | `-` | no-op |
| `hidden-session` | `tum-hidden` | honored |
| `color` | `auto` | honored |
| `common-commands` | `(all)` | honored |
| `verbose` | `off` | honored |

`tum config <key> <value>` sets the option live **and** persists it to `$XDG_CONFIG_HOME/tum/config` (a `key=value` file). `tum config --load` re-reads that file; `tum config --init` writes a commented default. Custom `@tum-*` keys not in the schema are listed with status `custom`.

---

## 10. Bash / Perl parity

Two interchangeable CLIs implement this spec:

- **`bin/tum`** (Bash) — the primary, single sourceable script.
- **`bin/tum.pl`** (Perl) — a feature-for-feature port.








Both speak the same `@tum-*` protocol: a pane created by one is correctly read by the other. `make test-perl` runs the whole 99-step suite (1297 assertions) against the Perl CLI via `t/lib/perl-shim.sh`; `make test-both` runs Bash then Perl and fails if either fails. The parity gate is the contract that the two CLIs never drift.

---

## 11. Test surface

99 step scripts under `t/steps/` (1297 assertions per CLI, 2594 total across both). Steps run against a private tmux socket (`tum-test`, `tmux -L tum-test -f /dev/null`), never the user's server. Every behavioral requirement above has a step that fails if it is not met; `make test-<id>` runs one step, `make test` runs all. See `docs/architecture.md` §5 for the harness.

---

## Companion documents

- `docs/architecture.md` — the block-level structure + in-depth maintainer guide.
- `docs/design-overview.md` — the one-page orientation (start here for usage).
- `docs/design-rationale.md` — the *why* behind the design.
- `docs/implementation.md` — the shorter *how it's built* overview.
- `docs/getting-acquainted.md` — the long-form user guide.
- `docs/commands-audit.md` — overlaps and gaps in the command surface.
- `docs/dynamic-layouts.md` — assembling a layout at run time from a script.
- `docs/historical/` — earlier specs + the build roadmaps (the journey).
