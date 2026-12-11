---
title: tum-break
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-break** — promote a borrowed pane to a standalone window

## SYNOPSIS

**tum break**

**tum break** **--pane** *index*|**--pane-id** *%id*

**tum break** **-h** | **--help**

## DESCRIPTION

Promote the shown borrowed pane (the same context-aware target **tum flip** and
**tum close** use) into its own window with `break-pane`. The pane keeps its
process; it is no longer managed (its `tum:` state is wiped), so it will not
appear in **tum ls**, will not flip-flop, and is not closeable by **tum close**.
It is an ordinary tmux window you can split, rename, or close directly.

This is the inverse of adopting a pane with **tum adopt**: break a utility out
when it has outgrown its side-pane role and deserves its own window.

## OPTIONS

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
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum break                 # the focused/shown borrowed pane becomes its own window
tum break logs            # break the named 'logs' pane out to its own window
tum break --pane %7       # break the explicit pane %7 (bypass name resolution)
# bound to a tum-root key (see tum-keymap(5))
```

## SEE ALSO

**tum-adopt**(1), **tum-flip**(1), **tum-close**(1), **tum-keymap**(5), **tmux**(1)
