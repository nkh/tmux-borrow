---
title: tum-toggle
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-toggle** — one-key side-pane: create, hide, or show

## SYNOPSIS

**tum toggle** \[*util*\] \[**-n**|**--new**\] \[**-P**|**--picker**\] \[**--hidden**\] \[**--name** *n*\] \[**--session** *name*\] \[**--** *cmd*...\]

**tum toggle** **-h** | **--help**

## DESCRIPTION

A single-key flip-flop for a side pane. Pressed
once with nothing managed for this host, it creates a **bash** side-pane (an
adhoc owned utility, `src=adhoc`). Pressed again, it hides that pane; pressed
again, it brings it back. One binding cycles create → hide → show → hide.

Resolution:

1. If a managed pane is shown for this host (or the focused pane is itself
   borrowed), toggle **hides** it — the same context-aware target **tum flip**
   uses.
2. Else if a hidden reusable pane exists for this host (pool, or owned whose
   home is this host), toggle **shows** it (chooser if several).
3. Else toggle **creates** — a bash side-pane with no argument; the named
   utility with a *util* argument (via **tum borrow**); or an ad-hoc command
   after **--** (via **tum borrow --owned --** *cmd*, so `tum toggle -- htop`
   runs htop beside the host instead of bash).

Use it for the "I want a temporary shell beside this pane that goes away when I
am done" case without writing a definition — and, with **--** *cmd*, the same
one-key cycle for any command.

A toggle pane is parked in a per-host `tum-toggle-<host>` lot and is **not** a
flip candidate: **tum flip** (with or without a slot) leaves it alone, so the
two commands never fight over the same pane. Use **tum toggle** to cycle it.

## OPTIONS

- **-n**, **--new**
    Only affects the **named-create** path (you pass a utility name and nothing
    is shown or hidden to reuse): it makes the instance **owned** by this host
    (home = host, so only this host can flip it back) instead of **pool**
    (reusable by any host) — equivalent to **tum borrow --owned**. It has no
    effect on (a) the default bash side-pane (already owned), (b) reuse of an
    existing shown/hidden instance, or (c) the hide/show cycle. Use it when you
    want a per-host copy of a utility that other hosts should not borrow.
- **--** *cmd*..., **--run** *cmd*...
    Run *cmd* as the ad-hoc side-pane instead of bash, via **tum borrow --owned --** *cmd*. `tum toggle -- htop` creates an htop side-pane; the next press hides it, the next shows it. Mutually exclusive with a *util* name (give one or the other).
- **--hidden**, **--bg**, **--background**
    Create the side-pane **hidden** (parked) instead of shown beside the host — the same parking primitive **tum borrow --hidden** uses. The first press creates it hidden; the next brings it back. Only affects the create path (ad-hoc side-pane), not the hide/show cycle or a named *util*.
- **--name** *n*
    Name the ad-hoc side-pane *n* (its `@tum-util` value) instead of deriving it from the command's basename. Only affects the ad-hoc create path (with **--** *cmd*, or the default bash); it is not the same as a *util* argument, which borrows a named definition.
- **-P**, **--picker**
    Accepted for consistency with **tum flip**; toggle is single-slot per host, so the chooser is not normally used.
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **--session** *name*
    Ensure the named stash exists (created at 200×100 if absent). toggle
    itself still parks its pane in the per-host `tum-toggle-<host>` lot (toggle
    panes are not flip candidates); *name* is only ensured to exist — handy right
    before a `tum borrow --session *name*` so the lot is ready. See
    **tum-session**(7).
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum toggle               # create a bash side-pane, then hide/show on repeat
tum toggle htop          # create/reuse the htop utility if nothing is shown
tum toggle -- htop       # ad-hoc: run htop (no definition needed), then cycle
tum toggle --hidden -- db   # create the db side-pane hidden; next press shows it
tum toggle --name shell -- bash   # ad-hoc bash named "shell"
tum toggle --session logs   # ensure lot 'logs' exists, then cycle the side-pane (still in tum-toggle-<host>)
# bind a key: bind-key Tab run-shell "tum toggle"
```

## SEE ALSO

**tum-flip**(1), **tum-borrow**(1), **tum-keymap**(5), **tmux**(1)
