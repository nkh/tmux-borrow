---
title: tum-close
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-close** — close borrowed panes via a picker, glob, or scope

## SYNOPSIS

**tum close** \[*glob*...\] \[**--session** *name*\]

**tum close** **--orphans**

**tum close** **--all** \[**--yes**\]

**tum close** **--multi** | **--picker**

**tum close** **--pane** *index*|**--pane-id** *%id*

**tum close** **-h** | **--help**

## DESCRIPTION

Close borrowed panes with `kill-pane`. The pane and all its state are gone —
close is immediate once you confirm the pick.

- Bare **tum close** (= **tum close --multi**) opens the picker over every
  managed pane (shown, hidden, orphan), each labelled `util (shown|hidden|orphan)`,
  and closes the ones you mark. tpick gives a live preview and multi-mark keys;
  without tpick the plain tum-chooser lists panes by number. A cancelled picker
  closes nothing — the safe default.
- **tum close --all** targets every managed pane; **--all --yes** skips the
  picker.
- **tum close --orphans** closes panes whose host pane is dead.
- **tum close** *glob*... closes every managed pane whose full name
  (`<ns>:<util>`) matches any glob.
- **tum close --session** *name* restricts the close to one stash session.

Inside a layout, a closed member is gone from the group and the remaining
members keep their layout id (the layout is just an id stamped on member panes).
Close is destructive; to park a pane without destroying it, use **tum flip**.

**tum close** is silent by default: the `closed N pane(s)` confirmation is
printed only with **-v** (or when `@tum-verbose` is on). The exit code is the
signal — 0 if at least one pane was closed, 1 if nothing matched or was picked.

## OPTIONS

- **--multi**, **-m**, **--picker**
    Open the picker over every managed pane and close the marked ones. This is
    also the default when no flag is given, so `tum close` and `tum close -m`
    are identical. Uses tpick (with a live preview) when available, else the
    plain tum-chooser.
- **--all**, **-a**
    Target every managed pane. Without **--yes**, the picker opens so you can
    deselect; with **--yes**, all are closed without prompting. **--all --yes**
    needs no picker at all.
- **--yes**, **-y**
    With **--all**, skip the picker and close every managed pane.
- **--orphans**
    Kill only managed panes whose host pane is dead (the utility is still alive
    but its host window/pane is gone).
- **--session** *name*
    Restrict the close to panes in stash session *name*. `--session toggle`
    is rejected (exit 2) — ambiguous with the `tum-toggle-*` lots. Also honored
    as a leading global (`tum --session X close`).
- *glob*...
    One or more positional name globs. Every managed pane whose full name
    (`<ns>:<util>`) matches any glob is closed. With **--session**, the match is
    limited to that session.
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
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and
    exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
# Pick panes (with preview) and close them (= bare `tum close`):
tum close
tum close -m

# Every managed pane; --yes skips the picker:
tum close --all
tum close --all --yes

# Kill only orphans (host pane dead):
tum close --orphans

# Kill by name glob, optionally within one session:
tum close top
tum close --session tum-hidden 'top' 'logs*'   # close only 'top'/'logs*' panes parked in the tum-hidden lot (closed, gone)

# Close an exact pane (by id, or by index in the current window):
tum close --pane-id %5
tum close --pane 1          # the pane at index 1 in this window

# bound to  t x  in the shipped tum-bindings.conf (see tum-keymap(5))
```

## SEE ALSO

**tum-flip**(1), **tum-push**(1), **tum-keymap**(5), **tmux**(1)
