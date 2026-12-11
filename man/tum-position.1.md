---
title: tum-position
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-position** — reposition the shown borrowed pane to a new side

## SYNOPSIS

**tum position** *right*|*left*|*top*|*bottom* \[*name*\] [**--session** *name*]

**tum position** **--pane** *index*|**--pane-id** *%id*

**tum position** **-h** | **--help**

## DESCRIPTION

Move a shown borrowed pane for the current host to a new side of the window
without restarting it. The pane parks briefly in the hidden session, then
rejoins beside the host with the orientation matching the side:

- **right** — `join-pane -h` (the default layout)
- **left** — `join-pane -h -b`
- **bottom** — `join-pane -v`
- **top** — `join-pane -v -b`

Any other value is rejected with `tum: bad side '<value>'` and exit 1 before any
tmux mutation (the side is checked directly, not inferred from an empty flag list).

The process keeps its pid (state is preserved). The pane keeps its CURRENT
size across the reposition: it is parked, then rejoined beside the host with
`join-pane -l` at the size it just had (clamped to the host's region so the
host never drops below `@tum-min-pane-size`), so there is no 50/50 flash on
the way to the new side. The new geometry, anchor, and side are captured into
`@tum-geometry`/`@tum-anchor`/`@tum-position` so a later **tum flip**
restores it on the new side.

The target is resolved the same context-aware way **tum flip** and **tum close**
use: the focused borrowed pane, else the host's single shown thing, else the
chooser.

- When several utilities are shown at once and no name is given, a picker opens
  listing every shown borrowed pane so you choose which to reposition —
  `tum position left` on its own never silently picks one for you.
- To skip the picker, name the utility explicitly: `tum position left logs`
  repositions the pane whose utility name is `logs` (and fails with "'logs' is
  not shown here" if it is not currently joined to this host).

## OPTIONS

- *name* (optional)
    The utility name to reposition, skipping the chooser when several panes are
    shown. Read from the pane's `@tum-util` option.
- **--pane** *index*
    Act on the pane at this 0-based index in the current window (the `N:` you
    see in `tmux list-panes`), bypassing the normal slot/name/focus resolution.
    Given before or after the command (`tum --pane 1 flip` or `tum flip --pane 1`).
    The index is window-local and fragile — a hidden (parked) pane leaves the
    window, so use **--pane-id** for a hidden pane. Resolved to an id via
    `list-panes`; out of range exits 2. Only `adopt`, `flip`, `push`, `pop`,
    `break`, `position`, `tag`, and `close` accept it; other commands exit 2.
- **--pane-id** *%id*
    Act on the pane with this exact tmux id (e.g. `%5`) — the stable, session-wide
    id. Same commands and resolution as **--pane**; use it for scripts or hidden
    panes (the id does not change when panes are added, removed, or reordered).
    Given before or after the command (`tum --pane-id %5 flip` or `tum flip
    --pane-id %5`).
- **--session** *name*
    Ensure the named stash exists (created at 200×100 if absent), then
    reposition. position still resolves its target across every lot — it does
    not re-scope to one session; see **tum-session**(7). After: the pane parks
    briefly in the hidden session, then rejoins the host window on the new side
    (its `@tum-geometry` updated so a later flip restores it there); *name* is
    guaranteed to exist.
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum position left        # move the borrowed pane to the left of the host
tum position bottom      # move it below the host (cross the split axis)
tum position right logs  # with several utilities shown, reposition 'logs' without the chooser
tum position top ranger  # reposition the named 'ranger' pane to the top
tum position left --session work   # ensure lot 'work' exists, then move the shown pane to the left
# bind keys: bind-key -T tum-root C-r run-shell "tum position right"
```

## SEE ALSO

**tum-flip**(1), **tum-toggle**(1), **tum-borrow**(1), **tum-keymap**(5), **tmux**(1)
