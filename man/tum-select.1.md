---
title: tum-select
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-select** — switch focus to a managed pane (by slot, regex, or picker)

## SYNOPSIS

**tum select** \[*slot*|*regex*\] \[**--picker**\] \[**--visible-only**\] \[**--show**\]

**tum select** **-h** | **--help**

## DESCRIPTION

Switch the client's focus to a managed utility pane. `select` is **not**
layout-scoped — any utility, in any session, can be selected.

A *slot* (a number) is the **tum slot** — the `Slot` column in `tum ls` (not the
tmux pane id, not a 1-to-N index). `tum select 3` switches focus to the pane
whose tum slot is `3`. tmux's own `display-panes` is a separate aid that shows
tmux's pane numbers; the argument to `select` is the tum slot.

A non-number argument is a **regex** matched against the utility full name
(`namespace:utility` for layout members, the bare name otherwise):

- exactly one match → switch focus to it;
- several matches → open the `select: pick a pane` picker;
- no match → error.

With **no argument**, a picker over every managed pane in the **current window**
is offered (tmux pane-cycling is per-window); pick one to switch focus to it.

**--picker** forces the fzf popup picker over every managed pane in the current
window, as `ls`-style rows (per **tum-ls**(1)); picking one switches focus.

The slot and regex searches span **all sessions** (so `tum select 3` can jump
you to a pane in another window/session); the no-arg and `--picker` pickers are
scoped to the current window.

## OPTIONS

- *slot*
    A number — the tum slot to switch to (exact match, all sessions).
- *regex*
    A regex matched against the utility full name. One match selects; several
    open a picker; none errors.
- **--picker**, **-P**
    Force the fzf popup picker over every managed pane in the current window.
- **--visible-only**
    Restrict the selection to **shown** utilities — panes whose host is live and
    that are not pushed or parked. On the slot and regex paths this filters
    matches (a hidden utility wearing the slot is not a hit); on the no-arg and
    **--picker** paths it also broadens the candidate list from the current
    window to **all sessions** (the default no-arg picker is current-window
    only). Hidden and parked utilities are excluded.
- **--show**
    Switch to the target's window before focusing. This is inherent in
    **tum select** — focus always crosses sessions — so **--show** is a no-op in
    effect; it exists so a binding or script can name the cross-session switch
    explicitly.
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum select 3            # switch to the pane wearing tum slot 3
tum select edit         # switch to the (one) utility matching 'edit'
tum select '^log'       # regex; one match selects, several open a picker
tum select              # picker over the current window's panes
tum select --picker     # fzf popup over the current window's panes
tum select --visible-only          # shown utilities only, across ALL sessions
tum select 3 --visible-only        # slot 3 only if it is currently shown
tum select '^log' --visible-only --show   # regex, shown only, switch to its window
```

## SEE ALSO

**tum**(1), **tum-ls**(1), **tum-flip**(1), **tmux**(1)
