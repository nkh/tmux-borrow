---
title: tum-formats
section: 5
header: tmux-borrow Manual
---

## NAME

**tum-formats** — the tum utility (`.util`) and layout (`.layout`) definition file formats

## SYNOPSIS

`~/.config/tum/<name>.util`

`~/.config/tum/<name>.layout`

## DESCRIPTION

Definitions live in one directory — `~/.config/tum/` (`XDG_CONFIG_HOME` is
respected) — with one file per utility (`<name>.util`) and one file per layout
(`<name>.layout`). Utilities and layouts share the directory. (FEAT-3: layouts
and utils installed by `make install` live under the data dir
`$(DATADIR)/layouts` and `$(DATADIR)/utils`; `tum borrow <name>` searches the
config dir, then the data dir, then `examples/`.)

The format is flat `key:value`, one entry per line: no sections, no hierarchy,
no quoting. The **filename is the name**; there is no `name:` field inside the
file, so name collisions are impossible. Layouts reference utility files by
name; there is no repetition.

Comments: everything after `#` on a line is ignored. A `#` must be preceded by
whitespace or start the line, so values containing `#` (such as a URL fragment)
are not split.

## UTILITY FORMAT (`.util`)

A `.util` file defines one utility. The following keys are reserved; every
**other** `key:value` line is an **environment variable** for the launched
process (see ENVIRONMENT VARIABLES).

- **`command`** *(required)* — the executable path or name to run.
- **`args`** *(optional)* — arguments to the command. May contain
  `{{placeholder}}` tokens filled from `input` keys.
- **`cwd`** *(optional)* — working directory. May contain `{{placeholder}}`
  tokens.
- **`slot`** *(optional)* — the default tag (any length). Auto-assigned on
  conflict and globally unique across the server. This is a *hint*, not a hard
  request: use `--tag` at create time to force a tag and error if it is taken.
- **`input`** *(optional, repeatable)* — declares a user-input argument prompted
  at create time (see THE INPUT KEY).
- **`use-process-env`** *(optional)* — if set, environment variables defined in
  the file are overridden by the calling process's environment when present
  there.
- **`exit`** *(optional)* — what happens when the command exits. Default
  `close`. See EXIT POLICY below.
- **`min-size`** *(optional)* — the minimum destination height in rows. Declaring
  it opts the utility into the size check (#29): `tum borrow` warns when the
  destination pane is smaller than this, or refuses with `--check-minimum-size`.
  The check is otherwise opt-in, enabled by `--check-size` or the global
  `@tum-check-small on`; the global minimum default is `@tum-min-pane-size`
  (used when a utility has no `min-size:`). See **tum-borrow**(1).
- **`tags`** *(optional)* — a comma-separated list of category labels for
  grouping and filtering, distinct from the flip key (which is one short handle).
  `tum ls` shows a Tags column when any utility has tags, and `tum ls --tag
  <label>` lists only utilities carrying that label. Whitespace around labels is
  trimmed, so `tags: monitoring, system` and `tags: monitoring,system` are
  equivalent. Example: `tags: monitoring, system, logs`.
- **`description`** *(optional)* — one line of human text describing the utility,
  shown in the definition picker preview and available for documentation. It is
  not a flip key and not a category. Example: `description: process viewer`.

`command` is the only required key. A utility runs until you close it
(**tum-close**(1)) or until its command exits (per `exit:`).

### EXIT POLICY

The `exit:` key controls what happens when the utility's command exits. The
policy is stamped on the pane as `@tum-exit` and applied at create time (no tmux
hooks); `tum ls` derives the dead/alive state on demand. Allowed values:

- **`close`** *(default)* — the pane is reaped when the command exits. `tum
  check --dead` reaps it. Use this for one-shot commands.
- **`keep`** / **`keep:failed`** — tmux `remain-on-exit` is set on, so the pane
  persists after the command exits (a dead pane). `tum ls` labels it `dead`. Use
  this to inspect a command's final output after it finishes. (`keep:failed` is
  recorded distinctly so a future `tum check --dead` pass can reap clean exits
  but keep failures; today both behave as `keep`.)
- **`shell`** — the command is wrapped so that after it exits, `$SHELL` (default
  `bash`) takes over the pane. The pane never dies. Use this for a command that
  sets up an environment you then want to interact in.
- **`shell:<cmd>`** — like `shell`, but `<cmd>` runs after the command exits
  instead of `$SHELL` (a single command word).

`keep` is meant for commands that do not exit instantly: `tum` sets
`remain-on-exit` immediately after creating the pane, but a command that exits
in under a millisecond can still race it. For instant commands, prefer `shell`.

## ENVIRONMENT VARIABLES

Any `key:value` line that is not a special key is an environment variable: the
key is the variable name, the value is its value. One variable per line, no
`env` prefix, no comma separation.

```
PGPASSWORD: secret
FOO: bar
```

A value may contain any character, including `,` and `=`.

At launch, the spawned process inherits the calling process's environment, then
the file's environment keys are applied on top (file values win over inherited).
The `use-process-env` key changes that order for keys that also exist in the
calling environment:

```
PGUSER: postgres
PGHOST: localhost
use-process-env: yes
```

With `use-process-env: yes`, if the user has `PGUSER` exported, that value is
used; otherwise `postgres` from the file is used. The file provides defaults;
the live environment wins for variables the user has set. Environment values
are static — they never contain `{{placeholder}}` tokens.

## THE INPUT KEY

Some utilities need an argument the user supplies at create time — a location
for a weather report, a file path for a log tail, a query for a database
console. The `input` key declares these; `args`, `cwd`, and `command` reference
them with `{{name}}` placeholders. `input` is repeatable; each line declares one
placeholder, optionally with a `default=` value and a `choices=` list:

```
command: curl
args: "-s wttr.in/{{location}}?format={{unit}}"
input: location
input: unit default=m            # a default is used when stdin is not a tty
input: mode choices=always,auto,never   # a choices list is offered interactively
```

At create time (or the create branch of **tum-borrow**(1)), every `input` is
prompted in declaration order **before** any tmux mutation, then substituted
into every `{{name}}` token in `args`, `cwd`, and `command`. **tum-borrow** that
reuses an existing instance never prompts — inputs are collected only when a new
instance is created. tum shells out to **tprompt** (a hard dependency for
`input:` declarations — install it or remove the `input:` lines) to do the
prompting: interactively on a tty; when stdin is not a tty, tum tees its stdin
into a temporary answers file and passes it to tprompt's `--answers-from` (one
line per input, in declaration order; an empty line takes the `default=`, and
`--answers-from /dev/null` means "use every default"). An input with no
`default=` is marked required in the spec, so a missing answer fails the
create naming the missing input rather than hanging. tprompt is invoked with
`--error-message`, so the failure reason (e.g. `tprompt: error: required
field 'x' is empty`) is tprompt's own; tum relays it to stderr
unconditionally — input prompting is an interactive request, so its failure
is never silent and is not gated on `--verbose`. `$VAR`/`${VAR}` in
`default`/`choices` are expanded from the environment.

Secret values are supplied interactively or via a secret provider, never stored
in definition files; secret prompts read without echoing.

## LAYOUT FORMAT (`.layout`)

A layout file is flat `key:value`, parsed by the same loop as a utility file.
Two keys are special; every **other** key is a **member entry** (see LAYOUT DSL).
There is no `members:` wrapper and no indentation.

The special layout keys:

- **`layout_id`** *(optional)* — the layout id stamped on member panes (as
  `@tum-layout`, e.g. `dev:` or `dev:grp3`). Defaults to the filename. This is
  the namespace a group flip toggles by (see **tum-flip**(1)).
- **`focus`** *(optional)* — which member gets focus when the layout is
  borrowed. The value is a member name, or `host` to focus the host pane.
  Defaults to `host`.

## LAYOUT DSL

Every non-special key in a layout file is a member entry. The key is the
**member name**; by default it matches a utility definition filename (so the
member runs `<member-name>.util`), unless the member is ad-hoc (`command=`,
below) or names a different utility via `utility=` (below). The value is its
placement, a comma-separated list of `attr=value` pairs:

```
<member-name>: anchor=<host|member-name>, side=<right|left|top|bottom>, size=<N%|Nc>
```

The member attributes:

- **`anchor`** *(optional, default `host`)* — the pane the member splits from.
  The special value **`host`** means the current host pane (the pane `tum borrow
  <layout>` was run from). Any other value is the name of another member in the
  same layout, allowing panes to nest (a member anchored to another member sits
  beside that member, not the host). See the `dev.layout` example below: `shell`
  anchors to `top`, and `htop` anchors to `shell`, so they stack on the host's
  right while `editor` takes the left.
- **`side`** *(required)* — which side of the anchor the member splits onto. One
  of `right`, `left`, `top`, `bottom`.
- **`size`** *(optional)* — the size of the new split. A **percentage** of the
  anchor (`N%`, e.g. `30%`) or a **cell count** (`Nc`, e.g. `80c`). Omit to let
  tmux pick an even split. Ignored for a `reuse=yes` member (a reused pane keeps
  its own captured geometry).
- **`command=<cmd>`** *(optional)* — the member is **ad-hoc**: `<cmd>` runs
  verbatim and no `.util` file is needed (the member name is still used as the
  utility name for state and slots). The command inherits the host's cwd and
  environment. A `command=` value cannot contain a comma (commas separate
  member attrs); for a command that needs commas, write a `.util` and reference
  it by name.
- **`utility=<name>`** *(optional)* — run the named utility definition instead of
  one named after the member. The member name (the key) is still the handle for
  state, slots, and `tum flip`; `utility=<name>` only selects which `.util`
  supplies the command, args, cwd, `input:` prompts, `choices=`, and `min-size:`.
  Use it when the member name should differ from the utility it runs:
  `monitor: utility=logs, side=right` runs `logs.util` but is flipped as
  `tum flip monitor`. A layout `args=` / `cwd=` on the same line override the
  utility's defaults (the layout value wins; a `{{placeholder}}` is filled from
  the layout value or prompted).
- **`reuse=yes`** *(optional)* — when the layout is borrowed, a **hidden**
  instance of the member's utility available to this host is brought into the
  group (joined beside its anchor) instead of spawning a duplicate. If none is
  hidden, a fresh pane is created and a note is printed to stderr. A reused pane
  keeps its own geometry; the declared `size=` is ignored for it. This makes a
  second `tum borrow <layout>` idempotent for that member.

## PREVIEW (`--preview`, #28)

`tum borrow --preview` splits an **empty placeholder** pane where the utility
would go and runs a tum-controlled process in it (a bash controller for the bash
port, a perl controller for the perl port — no Python). The controller owns a
modal key loop and prints a one-line marker, so the real utility is **not**
started during positioning:

- **`h` `j` `k` `l`** — move/resize the placeholder by 1 (vim directions).
- **`H` `J` `K` `L`** — move/resize by 5.
- **Enter** — **place**: the placeholder is closed and the host is re-split with
  the real utility at the chosen geometry; state (`@tum-*`) is stamped only now,
  the exit policy is applied, and the race-guard probe runs. A too-small placed
  pane warns via `min-size:` / `@tum-min-pane-size` (#29).
- **q / Esc** — **cancel**: the placeholder is removed and the window's prior
  pane geometry is restored. Because no state is stamped until place, cancel
  leaves no `@tum-*` cruft and no running utility behind.

The controller warns (in the placeholder) when a resize makes the pane smaller
than the utility's minimum. The same controller is reused by `tum flip
--preview` and `tum toggle --preview` (the latter via #73). See **tum-borrow**(1).

## PANE STATE OPTIONS (0.9.0)

Every managed pane carries its state as individual pane-scope tmux user options,
all prefixed `@tum-`. There is no serialized string and no parsing on read: `tum`
reads each field directly from its option. The pane title is never the source of
truth (it stays free for the program or the user). The options:

- **`@tum-util`** — the utility name.
- **`@tum-host`** — the host pane id (empty when the utility is hidden/parked).
- **`@tum-home`** — the home session, for owned utilities (empty for pool).
- **`@tum-slot`** — the flip slot key.
- **`@tum-geometry`** — captured geometry, e.g. `80x24` (renamed from `geom` in
  0.9.0).
- **`@tum-src`** — the source: `defined`, `adhoc`, or `adopted-*`.
- **`@tum-layout`** — namespace + group slot, e.g. `dev:` or `dev:grp3` (renamed
  from `lay`).
- **`@tum-session`** — the stash session name, e.g. `tum-hidden` (new in
  0.9.0).
- **`@tum-push`** — the push stack marker.
- **`@tum-geompct`** — the pane's share of its window at capture time, `Wp x Hp`
  percent (e.g. `25x100`), captured with the geometry.
- **`@tum-windims`** — the size of the window the pane lived in at capture time
  (e.g. `200x50`); a show compares this against the live window to pick the
  restore-vs-follow policy.
- **`@tum-anchor`** — the pane id the utility is joined BESIDE (its split
  parent in the tree); a show rejoins beside the recorded anchor when it still
  exists in the host's window.
- **`@tum-restorepolicy`** — the per-utility show policy (`restore`|`follow`),
  stamped from the `.util`'s `restore-policy:` field at create time; empty when
  the utility declares nothing (auto then applies).

A pane is *managed* when `@tum-util` is set. `tum_state_wipe` unsets every
`@tum-*` option. Pane options travel with the pane across `move-pane`/`join-pane`
(tmux 3.0+; tum requires tmux >= 3.2).

## RESTORE POLICY (SHOW-SIDE GEOMETRY)

When a hidden pane is revived (flip, borrow reuse, pop, complete), tum compares
the window's live size with `@tum-windims`:

- **unchanged** → **restore**: `join-pane -l` at the recorded `@tum-geometry`
  cells, beside `@tum-anchor`, on `@tum-position`'s side. A recorded size that
  no longer fits is clamped to the window (and to the anchor's region) so that
  no pane drops below `@tum-min-pane-size`; a clamped restore says so once
  under `-v`.
- **changed** → **follow**: the pane rejoins with a plain half-and-half split
  of its anchor's region; every other pane keeps its current size.

Overrides, in precedence order: `tum flip --strict` forces restore; the
pane's `@tum-restorepolicy` stamp (set at create time from the `.util`'s
`restore-policy:` field, values `restore`|`follow`) pins that one utility;
`@tum-restore-policy` (server option) pins `auto` (the default), `restore`,
or `follow` for every show. Auto is the unchanged-window rule above.

## POOL VS OWNED

Every managed utility is one of two types, set at create time and recorded in
`@tum-home`:

- **pool** — `@tum-home` is empty. The instance has no fixed owner, so once
  hidden it can be borrowed or flipped back by **any** host. This is the default
  result of `tum borrow <name>`, which reuses a hidden pool instance for the
  asking host before creating a new one.
- **owned** — `@tum-home` is the owning host's pane id. The instance is bound to
  one host; only that host can flip it back in by name. The result of
  `tum borrow --owned --run <name>` (a fresh owned named instance; MERGE-3).

Visibility is separate from type (see `@tum-host`): a utility is **shown** when
`@tum-host` is set (displayed beside that host) and **hidden** when `@tum-host`
is empty (parked in the lot). Flipping toggles `@tum-host`; the type
(`@tum-home`) never changes. So the reuse rule is: a hidden **owned** instance
returns to its home host only; a hidden **pool** instance can be borrowed by any
host. The difference is *who is allowed to bring it back*, not whether it is
shown. The **Host** and **Home** columns of `tum ls` show these two facts
separately (see **tum-ls**(1)).

## EXAMPLES

A minimal utility:

```
command: htop
slot: 1
```

A log viewer prompted for its file at create time, with pager defaults
overridable from the shell:

```
command: tail
args: -n 500 -f {{logfile}}
input: logfile
cwd: ~/projects/acme/var/log
slot: l
use-process-env: yes
PAGER: less
LESS: -RiX
```

**The shipped developer workbench** — `examples/dev.layout`, installed by
`make install` so `tum borrow dev` works on a clean install. Five panes: an
editor on the left of the host, `top` on the right, a shell under `top`, and
`htop` above that shell; the shell is the focus. Note the nested anchors
(`shell`→`top`, `htop`→`shell`), the `reuse=yes` members (idempotent on a second
borrow), the ad-hoc `command=` members, and `${EDITOR:-vi}` expanded by tum at
borrow time:

```
layout_id: dev
focus: shell
editor: anchor=host,  side=left,   size=30%, command=${EDITOR:-vi}
top:    anchor=host,  side=right,  size=50%, reuse=yes, command=top
shell:  anchor=top,   side=bottom, size=50%, reuse=yes, command=bash
htop:   anchor=shell, side=top,    size=40%, command=htop
```

**A three-pane coding layout** — editor on the right (60%), a terminal under the
host (20%), and logs under the terminal (30%). `logs` anchors to `term`, so both
sit on the bottom while `editor` takes the right; `editor` gets the focus:

```
layout_id: code
focus: editor
editor: anchor=host, side=right,  size=60%
term:   anchor=host, side=bottom, size=20%
logs:   anchor=term, side=bottom, size=30%
```

## SEE ALSO

**tum**(1), **tum-borrow**(1), **tum-adopt**(1),
**tum-keymap**(5)
