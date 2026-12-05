---
title: tum-push
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-push** — detach a borrowed pane onto the LIFO stack

## SYNOPSIS

**tum push**

**tum push** **--pane** *index*|**--pane-id** *%id*

**tum push** **-h** | **--help**

## DESCRIPTION

Detach the focused borrowed pane onto a LIFO stack. The pane parks in the hidden session with no host; its geometry is recorded and a push sequence number is stamped on its state. Push is how you hand a utility to another session: push here, **tum pop** there.

Push is context-aware like **tum flip** and **tum close**: from a focused borrowed pane it pushes that pane; from a host with one borrowed thing it pushes that; from a host with several it opens the chooser.

Push is independent of the pool/owned distinction — `home` is untouched, and a pushed pane attaches to whoever pops it. A pushed pane has no host and is **not** reachable by **tum flip**; bring it back only with **tum pop**. Non-contiguous sequence numbers are fine, since panes may be closed between pushes.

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
tum push                 # focused borrowed pane (or host's single) onto the stack
tum push logs            # push the named 'logs' pane onto the stack
tum push --pane %7       # push the explicit pane %7 (bypass name resolution)
# bound to  t p  in the shipped tum-bindings.conf
# then in another session:  tum pop
```

## SEE ALSO

**tum-pop**(1), **tum-flip**(1), **tum-close**(1), **tmux**(1)
