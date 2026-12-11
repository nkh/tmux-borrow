---
title: tum-complete
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-complete** — idempotently ensure a utility is shown

## SYNOPSIS

**tum complete** \[*target*...\] \[**--session** *name*\]

**tum complete** **--picker**

**tum complete** **-h** | **--help**

## DESCRIPTION

Bring the target(s) to **shown**: a hidden pane is shown, a missing one is
created (via **tum borrow**), and an already-shown one is left alone. This is
the idempotent counterpart to **tum flip** (which toggles) and **tum borrow**
(which may rearrange). Use it from a binding that must guarantee a utility is
visible without disturbing what is already shown.

**complete vs flip.** `tum complete` is *ensure-visible* (idempotent; never
hides). `tum flip` is a *toggle* (not idempotent; hides a shown pane). Both
borrow a missing target — complete leaves it shown, flip then flips it. See
**tum-flip**(1) for the full comparison.

A *target* is a utility name, a `namespace:utility` pair, or a glob, resolved
the same way as **tum flip** / **tum close** (see **tum**(1) PREFIX MATCHING
and the namespace rules in **tum-formats**(5)). With no target, a picker over
every on-disk `.util` is offered.

## OPTIONS

- **--picker**
    Force the picker even when a target is given. (Also accepted as a leading
    global: `tum --picker complete`.)
- **--position** *side*, **--side** *side*
    Wins for this invocation only (a leading global). Applies to newly created
    panes.
- **--session** *name*
    Ensure the named stash exists (created at 200×100 if absent). complete
    is **ensure-visible**, so it does **not** route a missing target into the
    lot — a missing target is created beside the host (visible), a hidden one
    (in any lot) is shown, a shown one is left alone. After: the target is
    visible beside the host as usual; *name* is guaranteed to exist for a
    following `tum borrow --session *name*`. See **tum-session**(7).
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum complete top           # show top if hidden, create if missing, no-op if shown
tum complete dev:top logs  # ensure two targets are shown
tum complete               # picker over every defined utility
tum complete top --session monitoring   # ensure lot 'monitoring' exists, then ensure 'top' is visible beside the host
```

## SEE ALSO

**tum-borrow**(1), **tum-flip**(1), **tum**(1), **tum-formats**(5)
