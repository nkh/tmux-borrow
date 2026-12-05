---
title: tum-ls
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-ls** — list every utility pane across all sessions

## SYNOPSIS

**tum ls** \[**--color**\[*=when*\]\] \[**--popup**|**-p**\] \[**--status**\] \[**--full**\] \[**--tag** *label*\] \[*REGEX*...\]

**tum ls** **-h** | **--help**

## DESCRIPTION

List every managed utility pane across all sessions, queried from `tmux list-panes -a`. The global view: any session can borrow from the shared pool, so this is where you see where every instance lives and what it is bound to.

One or more *REGEX* positional arguments filter the list: a row is shown only if
its **Utility** name **or** its **Layout** id matches at least one regex.
Several regexes are OR-ed. With no regex, every managed pane is listed (the
default). Matching is a case-sensitive regex against the full name
(`namespace:name` for members; the bare name for pool utilities), so `tum ls
'^sh'` lists only rows whose utility or layout begins with `sh`.

Columns (left to right):

- **Utility** — the utility's name (the `util` field from its `.util` / `.layout`).
- **Layout** — `<namespace>:<group-slot>` when the pane belongs to a borrowed
  layout group, else `-`. The `namespace` is the layout's name (`layout_id`, or
  the filename); the `<group-slot>` is a single character (a digit or a letter)
  picked as the first free one across the whole tmux server when the layout was
  borrowed, and stamped on every pane in that layout group — which is why every
  member of `dev` shows the same `dev:5`. It is not a version or an instance
  counter: it is the **group flip handle**. `tum flip <group-slot>` (e.g.
  `tum flip 5`) flips every pane in the `dev` group together; each pane *also*
  has its own private slot in the **Slot** column, so `tum flip 3` flips just
  that one pane. See **tum-flip**(1).
- **Host** — the pane this utility is currently displayed beside (a pane id), or `-` when hidden/parked. This is *where it is shown now*.
- **Home** — the owning pane for an **owned** instance, or `-` for a **pool** instance. This is *who it belongs to* — distinct from Host: a pool utility has Home `-` even while shown beside some Host; an owned utility's Home is fixed whether it is shown (Host set) or hidden (Host `-`).
- **Type** — `pool` (Home empty — reusable by any host; the result of `tum borrow` / `tum borrow --run <name>`) or `owned` (Home set — bound to one host; the result of `tum borrow --owned --run <name>` / `tum borrow --owned`).
- **Slot** — the flip slot (a short key you `tum flip <slot>`).
- **Geom** — last captured geometry `WxH`.
- **Age** — time since the pane was created (e.g. `3m` / `2h` / `1d`; `-` for panes created before 0.10.0).
- **Pane** — the utility pane's own id.
- **Pid** — the pid of the process running in the utility pane (`tmux`'s `#{pane_pid}`);
  the actual running process, so `ps`, `/proc/<pid>`, and other process tools address
  it directly. `-` for a dead pane whose process has exited.
- **State** — `shown`, `hidden`, `pushed`, or `orphan`.
- **Tags** — *(conditional)* the utility's `tags:` category labels (comma-joined),
  shown only when any listed utility declares tags, or when `--tag` filters. See
  **tum-formats**(5).
- **Command** — *(conditional)* the command and arguments the pane is running,
  read from `/proc/<pid>/cmdline` (the actual process argv, so adhoc
  `tum borrow --run` commands appear too, not just defined utilities). Shown only
  with `--full`.

A `-` in Home with Type `pool` is normal, not an error: pool utilities have no home by design. A **Session** column (the stash session name) appears right of Pane only when more than one session is in use, a **Tags** column appears when any utility carries tags, and a **Command** column appears last with `--full`. **Pid** is always shown. When no panes are managed, `tum ls` prints `(no managed panes)` instead of an empty table.

## OPTIONS

- *REGEX*...
    Zero or more regexes. A row is listed only if its Utility name or Layout id
    matches at least one regex (OR-ed). No regex lists every managed pane.
- **--color** \[*when*\]
    Color the State column. *when* is `always`, `auto` (the default — color when
    stdout is a tty), or `never`. `--color` with no value means `always`. The
    global `@tum-color` option (or `--color` on the **tum**(1) wrapper) sets the
    default for every command that prints state.
- **--popup**, **-p**
    Render the full (untruncated) table in a tmux popup, so a narrow terminal
    still shows every column. When there is no attached client (e.g. a script),
    the full table prints to stdout instead. (`-u` was a back-compat alias for
    `-p`; it is removed — use `-p`.)
- **--status**
    Compact glyph view, one line per pane: `<glyph> <utility> <state>`. The
    glyphs are `§` shown, `÷` hidden, `↧` pushed, `!§` orphan, `†` dead. No
    table, no popup — a quick at-a-glance state scan.
- **--full**
    Add a **Command** column showing the command and arguments the pane is
    running, read from `/proc/<pid>/cmdline` (the actual process argv — adhoc
    `tum borrow --run` commands appear too, not just defined utilities); falls
    back to the command name (`#{pane_current_command}`) when `/proc` is
    unreadable. The **Pid** column is shown whether or not `--full` is given.
- **--tag** *label*
    List only utilities whose `tags:` include *label* (whitespace-trimmed, so
    `tags: monitoring, system` matches `--tag system`). When set, the **Tags**
    column is shown even if it would otherwise be omitted. See **tum-formats**(5).
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum ls                   # every utility pane, everywhere (columns sized to fit)
tum ls --popup           # the full table in a popup (narrow-terminal friendly)
tum ls --status          # compact glyph view (§ shown, ÷ hidden, ↧ pushed, …)
tum ls --full            # add the Command column (Pid is always shown): see the argv
tum ls '^sh'             # only rows whose utility or layout begins with 'sh'
tum ls '^sh' 'logs$'     # OR-ed: rows matching '^sh' OR ending in 'logs'
tum ls --tag monitoring  # only utilities tagged 'monitoring' (Tags column shown)
# bound to  t g l  in the shipped tum-bindings.conf
```

## SEE ALSO

**tum-check**(1), **tum-status**(1), **tmux**(1)
