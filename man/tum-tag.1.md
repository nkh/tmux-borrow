---
title: tum-tag
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-tag** — rename a pane's flip tag at runtime (globally unique)

## SYNOPSIS

**tum tag** *ref* *newtag*

**tum tag** *newtag*

**tum tag** **--pane** *index* *newtag* | **--pane-id** *%id* *newtag*

**tum tag** **-h** | **--help**

## DESCRIPTION

Rename the flip tag of a managed pane to *newtag* without recreating it. The
pane's process keeps running; only its `@tum-slot` option changes, so a
subsequent **tum flip** *newtag* targets it under the new key. A tag can be any
length (a single character like `3`, or a word like `logs`); it must be
**globally unique** across the whole server, so **tum tag** refuses if another
pane already owns *newtag*.

In the two-argument form, *ref* identifies **which** pane to retag: it matches
the pane's **current tag** or its **utility name** (exact match). A tag match is
unique (at most one pane); a utility-name match can hit several (two `tum borrow --run
htop` panes both have utility name `htop`). When *ref* matches more than one
pane, the **picker** pops up so you choose which to retag.

With one argument (no *ref*, no **--pane*), `tum tag <newtag>` resolves its
target in this order (BUG-1: the hidden fallback is what was missing):

1. the **focused borrowed pane** (tag it);
2. else, if exactly **one hidden reusable** utility exists, tag that one;
3. else, if **several hidden reusable** utilities exist, open the tag picker
   (`tag: pick a pane to retag to '<newtag>'`);
4. else, error.

A pane beside your host that is already *shown* is also a candidate (the
focused-or-shown resolution runs first). With **--pane**, the target is the
explicit pane id, bypassing resolution entirely.

## OPTIONS

- **--pane** *index* *newtag*
    Retag the pane at this 0-based index in the current window (the `N:` you see
    in `tmux list-panes`) with *newtag*, bypassing the normal tag/name resolution.
    Given before or after the command (`tum --pane 1 tag mytag` or `tum tag
    --pane 1 mytag`). The index is window-local and fragile — a hidden (parked)
    pane leaves the window, so use **--pane-id** for a hidden pane. Resolved to an
    id via `list-panes`; out of range exits 2. Only `adopt`, `flip`, `push`, `pop`,
    `break`, `position`, `tag`, and `close` accept **--pane**/**--pane-id**; other
    commands exit 2.
- **--pane-id** *%id* *newtag*
    Retag the pane with this exact tmux id (e.g. `%5`) with *newtag* — the stable,
    session-wide id. Use it for scripts or hidden panes.
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit.

## EXAMPLES

```
tum tag 2                # focused borrowed pane now flips on tag 2
tum tag logs             # ... now flips on tag 'logs'
tum tag htop mytop       # find the pane tagged/util-named 'htop', retag to 'mytop'
tum tag --pane-id %5 build  # retag pane %5 to 'build' (--pane 1 for index 1)
```

## SEE ALSO

**tum-borrow**(1), **tum-flip**(1), **tum**(1), **tum-formats**(5)
