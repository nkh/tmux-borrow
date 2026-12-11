---
title: tum-pop
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-pop** — attach the top of the push stack to the current host

## SYNOPSIS

**tum pop** [**--session** *name*]

**tum pop** **--pane** *index*|**--pane-id** *%id*

**tum pop** **-h** | **--help**

## DESCRIPTION

Attach the highest-push pane from the stack to the current host pane, at the geometry recorded when it was pushed. The pane is consumed from the stack — its push field is cleared and its host is set to the current pane. The restore rides the join itself (`join-pane -l` at the recorded size, clamped so nothing drops below `@tum-min-pane-size`; a window that has changed is followed with a fair share of the anchor's region, exactly like **tum flip**'s show side) — there is no appear-then-resize flash and no neighbor-squashing resize.

The stack is `list-panes -a` filtered to panes whose state carries a `push` field, sorted by push value descending, so **tum pop** is LIFO: the last thing pushed is the first thing popped. Push several utilities from anywhere, then pop them one by one to assemble a working set — no layout file needed.

Pop is independent of pool/owned: `home` is untouched. If the stack is empty, pop does nothing.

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
- **--session** *name*
    Ensure the named stash exists (created at 200×100 if absent), then
    pop. pop still draws from the **whole** push stack across every lot — it
    does not re-scope to one session; see **tum-session**(7). After: the
    top-of-stack pane reattaches beside the current host at its recorded
    geometry (its `push` field cleared, `host` set to this pane); *name* is
    guaranteed to exist.
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum pop                  # attach the most-recently-pushed pane here, at its geometry
tum pop --session work   # ensure lot 'work' exists, then pop the stack top beside this host
tum pop --pane %7        # pop the explicit pane %7 off the stack (no LIFO pick)
# bound to  t P  in the shipped tum-bindings.conf
```

## SEE ALSO

**tum-push**(1), **tum-flip**(1), **tmux**(1)
