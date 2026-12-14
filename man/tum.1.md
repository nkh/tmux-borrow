---
title: tum
section: 1
header: tmux-borrow Manual
---

## NAME

tum — borrow, reuse, and flip-flop utility panes inside tmux

## SYNOPSIS

**tum** *command* \[*args*...]

**tum** **-h** | **--help**

**tum** *command* **-h** | **--help**

## DESCRIPTION

**tum** manages "borrowed" utility panes (htop, a log tail, an editor, a DB
console, …) beside your host pane in tmux. A utility is defined once in a
`.util` file; `tum borrow` attaches an instance beside the current pane, and
`tum flip` hides/shows it without losing its process. Instances are reused
according to their type: an **owned** hidden instance returns to its home host
only; a **pool** hidden instance can be borrowed by any host; and `tum borrow --run <name>`
makes a fresh pool instance (or an owned one via `--owned`). See
**tum-formats**(5) for the full pool-vs-owned model.

## COMMANDS

Every command below may be invoked by its shortest unambiguous prefix (see
PREFIX MATCHING). Man pages exist for each: **tum-\<cmd\>**(1).

- **tum adopt** \[*name*\] \[**--others**|**--window**\] \[**--hide**\] \[**-o** *path*\]
    Adopt the current pane or the window's other panes as a utility.
    `--hide` parks adopted panes hidden; `-o` writes the `.util` to a path.
- **tum bindings** \[**--reference**|**-r**\] \[**--popup**|**-p**\]
    List the bindings registered on this server (live). --reference: the suggested keymap.
    Registering is deliberate: **tum-register-bindings** (take the defaults,
    copy & edit, or your own file). Bound to <prefix> B. See
    **tum-bindings**(1) and **tum-keymap**(5).
- **tum borrow** \[*util*|*layout*\] \[*options*\]
    Attach a utility (or layout) beside the host pane.
    Reuses a hidden instance for this host, a pool instance, or creates a new one.
    With no argument, open the chooser. Create-time options: **-f**/*--profile* *file* load a `.util`/`.layout`
    by path (a bare path as the name also works); **--tag**/*--slot* *key* set the
    flip slot; **--set** *key=value* (repeatable) override any field; **--position**
    *side* create on left/right/top/bottom; **--owned** bind the new instance to
    this host (owned, not pool). **--** *command* [*args*...] runs an
    adhoc utility with no `.util` file (name it before `--`, else the command's
    basename). See **tum-borrow**(1).
- **tum break**
    Promote a borrowed pane to a standalone window.
    It is no longer managed.
- **tum check** \[**--cleanup**|**--dead**\]
    List orphans; exit 0 clean / 1 orphans.
    **--cleanup** re-homes orphans to the hidden session; **--dead** reaps
    exited panes (honoring the exit policy). (`tum cleanup` is gone; MERGE-1.)
- **tum close** \[*name*...\] \[--multi\] \[--all\] \[--orphans\]
    Close borrowed panes via a picker; --all/--orphans.
    Bare `tum close` is the same as `tum close --multi`: it opens the picker over
    every managed pane and closes the marked ones. `--all --yes` closes every
    managed pane without prompting. See **tum-close**(1).
- **tum complete** \[*target*...\]
    Idempotently ensure a utility is shown.
    Hidden becomes shown, missing is created, shown is left alone.
    See **tum-complete**(1).
- **tum config** \[*key* \[*value*\]\]
    List, get, or set @tum-* options.
    See **tum-config**(1).
- **tum create** \[*util*|**--run** *cmd*...\] \[**--to** *host*\] \[**--park** *stash*\] \[**--side** *s*\] \[**--size** *sz*\] \[**--tag** *k*\] \[**--owned**\] \[**--print-pane-id**\]
    The creation primitive: make a new pane running a command.
    Beside a host or parked in a stash. Always creates fresh; the id is
    printed when piped (silent in a terminal). See **tum-create**(1).
- **tum flip** \[*match*...\] \[**--picker**\] \[**--group**\]
    Hide or show a thing by tag or name; `--picker`/`--group` flags.
- **tum help** \[*command*\]
    Show a command synopsis, or this index.
    `tum help <cmd>` equals `tum <cmd> --help`; bare `tum help` prints this index.
- **tum hide** \[*tag*|*pane-id*\] \[**--lot** *stash*\] \[**--print-pane-id**\]
    Stash a shown pane (the inverse of borrow).
    Idempotent: a pane already stashed is a no-op. The id is printed when
    piped. See **tum-hide**(1).
- **tum install** *file* \[**--type** *layout*|*util*\]
    Copy a `.layout`/`.util` into the data dir.
    `tum borrow <name>` then finds it; `--type` is auto-detected. See **tum-install**(1).
- **tum list** \[**--type** *layout*|*util*\]
    List installed layouts + utils (distinct from `tum ls`).
    See **tum-list**(1).
- **tum ls**
    List every utility pane with its state.
    Across sessions, with type (`pool`/`owned`).
- **tum move** **--from** *pane*|*tag* **--to** *host*|**--to-lot** *stash*|**--to-window** *win*|**--purge** \[*options*\]
    Relocate a pane to a host, stash, a window, or destroy it.
    `hide`/`close`/`break` compose from it. The id is printed when piped.
    See **tum-move**(1).
- **tum pop**
    Reattach the top of the LIFO stack.
- **tum position** *right*|*left*|*top*|*bottom* \[*name*\]
    Reposition a shown pane to a new side.
    The process survives and its geometry is recaptured. With several utilities
    shown and no *name*, a chooser opens to pick which one; naming one
    (`tum position left logs`) repositions it directly. See **tum-position**(1).
- **tum push**
    Detach the focused pane onto the LIFO stack.
- **tum query** \[*filters*\] \[**--tsv**|**--json**|**--table**\] \[**--fields** *list*\] \[**--print-pane-id**\]
    List managed panes as table, TSV, or JSON for scripts.
    Filters: --state/--session/--tag/--fields. See **tum-query**(1).
- **tum remove** *name* \[**--type** *layout*|*util*\]
    Remove an installed layout/util by name; **--type** disambiguates.
    See **tum-remove**(1).
- **tum restore** *file* \[--session *name*\]
    Rebuild panes from a `tum save --window` snapshot.
- **tum save** \[--json\] \[-o *path*\]
    Snapshot every managed pane (layout or JSON).
    See **tum-save**(1).
- **tum select** \[*slot*|*regex*\] \[--picker\]
    Switch focus to a managed pane (slot, regex, or picker).
    A tum slot is a number; a non-number is a regex on utility names. See **tum-select**(1).
    See **tum-select**(1).
- **tum status**
    Emit status-bar glyphs for host/borrowed/orphan.
    A host shows the glyph when a utility is parked for it, a borrowed pane shows
    glyph + name, an orphan gets a `!`.
- **tum swap** \[\[*out*\] *in*\]
    Exchange a utility with a hidden one, preserving its place.
    0/1/2 args: bare picks the incoming from every hidden pane; one
    *name*/*slot* brings that hidden pane in (focused out); two *out* *in*
    swap named panes. Distinct from **tum flip**: swap parks the outgoing and
    brings the hidden target into its exact spot. See **tum-swap**(1).
- **tum tag** *ref* *newtag* \[or *newtag* \]
    Rename a pane's flip tag. The process survives (no re-create).
    *ref* finds the pane (its current tag or utility name); *newtag* is the new
    globally-unique tag. One arg: the focused shown pane. See **tum-tag**(1).
- **tum toggle** \[*util*\] \[**--run** *cmd*\] \[**--hidden**\] \[**--name** *n*\]
    One-key side-pane: hide, show, or create.
    `--run`/`--hidden`/`--name` for ad-hoc side-panes (parity with borrow/run).

## PREFIX MATCHING (0.9.0)

Every command may be invoked by its shortest unambiguous prefix. **tum bo** runs
**tum borrow**; **tum f** runs **tum flip**. When a prefix matches more than one
command, tum prints the candidate list and exits 2:

```
$ tum c
tum: 'c' is ambiguous — check cleanup close command complete config
  (use a longer prefix; e.g. 'tum ca …')
```

An **exact** match wins over a prefix match even when the name is also a prefix
of another command, so **tum pop** runs `pop` (not `popup`). Options (`--position`, `--no-popup`, …) are filtered out before
the trie sees the command token, so they never participate in prefix matching.

## OPTIONS

- **-V**, **--version**
    Print the tum version (`0.10.0`) and exit. Top-level only: `tum borrow -V`
    is an error. Extra arguments after **-V** are ignored.
- **-f** *file*, **--profile** *file*
    Global flag (before the command): load the utility/layout definition from *file*
    instead of `~/.config/tum/`. Re-injected as a per-command flag, so
    `tum -f file borrow X` and `tum borrow -f file X` are equivalent. A bare file
    path as the utility name (`tum borrow ./my.util`) auto-loads too.
- **-h**, **--help**
    Print a short synopsis (extracted from this manpage's source) for the given
    command, or the command index for bare **tum**.

### Global options (0.9.0)

These flags may appear before the command token and are parsed once at the
dispatcher top into internal globals; per-command handlers read the globals.
Placing them after the command is still accepted by commands that carry their
own option parsing during the migration, but the canonical form is leading.

- **--position** *side*
    Default side (`right`/`left`/`top`/`bottom`) for create/show actions this
    invocation. Wins for the invocation only.
- **--no-popup**
    Force inline fzf instead of a `display-popup`, even inside tmux.
- **--popup-size** *WxH*
    Set the picker/popup size for this invocation. Accepts **cells** (`90x40` —
    90 columns by 40 rows) or **percent** (`80%x60%`). The default is `80%x60%`
    (scales with the window). Also settable persistently via
    `tum config popup-size` (the `@tum-popup-size` option, see **tum-config**(1))
    or the `TUM_POPUP_SIZE` env var; the flag wins for the invocation. This is a
    global flag — it works on every command that opens a popup/picker, either
    leading (`tum --popup-size 90x40 close`) or trailing
    (`tum close --popup-size 90x40`).
- **--picker**
    Force the picker to show even when the target is unambiguous. Lists both
    shown and hidden panes.
- **--session** *name*
    Operate on session *name* instead of the default. `toggle` (the literal
    word) is rejected where it would be ambiguous.
- **--pane** *index*
    Act on the pane at this 0-based index in the current window (the `N:` from
    `tmux list-panes`), bypassing normal resolution. Resolved to an id via
    `list-panes`; out of range exits 2. Window-local and fragile (a hidden pane
    leaves the window) — use **--pane-id** for a stable target.
- **--pane-id** *%id*
    Act on the pane with this exact tmux id (e.g. `%5`), bypassing normal
    resolution. The stable, session-wide id — use for scripts or hidden panes.
    Both **--pane** and **--pane-id** are accepted by `adopt`, `flip`, `push`,
    `pop`, `break`, `position`, `tag`, and `close`; other commands exit 2.
- **--color** \[*always*|*auto*|*never*\]
    Color the `ls` table and picker entries. `always` forces color on (overrides
    `NO_COLOR`); `never` forces it off; `auto` (the default) is on for a tty
    stdout without `NO_COLOR`, off otherwise. Also settable persistently via
    `@tum-color` (see **tum-config**(1)). A bare `--color` means `always`.
- **all-commands**
    `tum --all-commands` prints the full command index, ignoring a
    `@tum-common-commands` filter (issue 4). Every command works regardless of
    the visible set.
- **--dry-run**
    Print every tmux command tum would run to stderr without executing it.
- **--verbose**, **-v**
    Narrate: print the result pane id (and other create/show results) to stdout
    even at an interactive terminal. By default those results are silent when
    stdout is a tty (you can see the pane appear) and printed only when stdout
    is a pipe — so `p=$(tum borrow ...)` keeps working either way. Also
    surfaces **error messages** on stderr (see *Error reporting* below). Also
    settable persistently via `@tum-verbose` (see **tum-config**(1)).

    **Action commands** are likewise silent on a terminal unless **-v**:
    **close** (`closed N pane(s)`), **cleanup** (`cleaned up N pane(s)`),
    **config** *set* (`tum config: @tum-…=… (live; saved to …)`), **save
    --window -o** (`saved window … -> …`, stderr), and **adopt --others**
    (`adopted N pane(s) as group slot …`, stderr) print their confirmation only
    with **-v** or `@tum-verbose`. Commands whose job is to show output (**ls**,
    **status**, **bindings**, **help**, **config** *get*, **check**) and
    interactive commands (**run**, any picker) are unaffected.
- **--popup**
    Surface error messages in a `tmux display-popup` instead of suppressing
    them. Most tum commands run via key bindings where stderr is lost, so by
    default errors are **silent** and the exit code is the signal; `--popup`
    makes a binding-triggered error visible without a terminal. Falls back to
    stderr when headless (no attached client).
- **--json**
    Print create/show results as `{"pane":"<id>"}` JSON, for scripts.

### Error reporting

Most tum commands are driven by tmux key bindings, where stderr is never seen.
So an error message printed to stderr would be lost — the **exit code** is the
signal. By default, errors are therefore **silent**; `--verbose`/`-v` (or
`@tum-verbose`) prints them to stderr, and `--popup` shows them in a tmux
`display-popup` (a binding-friendly way to see what failed). Errors that occur
*inside* a popup (e.g. a binding that opens one) print to the popup's TTY
directly, since tmux cannot nest display-popups.

    tum --verbose borrow no-such-util   # print the error to stderr
    tum --popup swap                    # pop up the error (binding-friendly)

### Environment

- **TUM_DEBUG=1**
    Trace every tmux command to stderr as `tum+ tmux ...`. Off by default.
- **TUM_NO_POPUP=1**, **TUM_POPUP_SIZE**
    Env-var equivalents of **--no-popup** and **--popup-size**.
- **TUM_NO_TPICK=1**
    Force tum's internal numbered-list picker even when `tpick` is on `PATH`.
    By default tpick is auto-used when installed (see **tum-config**(1)); set
    this to opt out and use the plain numbered list.

## EXAMPLES

```
tum borrow htop          # attach htop beside this pane (reuse or create)
tum borrow top --tag t   # attach 'top' and bind it to flip-slot t
tum borrow -f ./my.util  # load a .util by path (no install into ~/.config/tum)
tum borrow htop --position left --set args=-C 5
tum borrow logs -- tail -F /var/log/syslog   # adhoc pool utility NAMED 'logs' (no .util file)
tum borrow --run editor           # a fresh POOL editor (any host can flip it in)
tum borrow --owned --run editor   # an OWNED editor bound to this host
tum borrow -- htop          # adhoc pool htop (no .util file)
tum borrow --run db -- bash -lc 'psql -h pg'          # adhoc pool utility NAMED 'db'
tum position left logs   # with several shown, reposition 'logs' without the chooser
tum close                # = tum close --multi: pick panes and close them
tum tag 2                # retag the focused borrowed pane to slot 2
tum flip                 # hide/show the focused borrowed thing
tum ls                   # see every utility pane and its state
```

## FILES

- *~/.config/tum/*.util*
    Utility and layout definitions. See **tum-formats**(5).

## SEE ALSO

**tmux**(1), **tum-formats**(5), **tum-keymap**(5), and the per-command pages
**tum-borrow**(1), **tum-flip**(1), **tum-toggle**(1),
**tum-position**(1), **tum-tag**(1), **tum-break**(1), **tum-close**(1),
**tum-push**(1), **tum-pop**(1), **tum-adopt**(1), **tum-ls**(1),
**tum-check**(1), **tum-status**(1),
**tum-complete**(1), **tum-save**(1),
**tum-restore**(1), **tum-config**(1), **tum-bindings**(1),
**tum-swap**(1). The long-form guide is **docs/getting-acquainted.md**; the
command overlap/gap audit is **docs/commands-audit.md**.
