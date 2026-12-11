---
title: tum-bindings
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-bindings** — list every key binding (stdout; --popup for a read-only reminder)

## SYNOPSIS

**tum bindings** \[**--popup**|**-p**\]

**tum bindings** **-h** | **--help**

## DESCRIPTION

**tum bindings** prints the binding table to stdout, one row per binding: the
tmux key *table*, the *key*, and the **tum** command (or `switch-client` table)
the binding runs. The source is the shipped `tum-bindings.conf` — the same file
`tum` sources for its keymap, so the list and the keys can never disagree.

It is read-only: it never runs a binding. Pipe the output into a pager if you want:

    tum bindings | less

**--popup** (or **-p**) wraps the same text in a read-only `tmux display-popup`
— a quick reminder of what each key does; press Enter to close. Headless (no
attached client) or no `display-popup` available: it falls back to stdout so the
list still shows.

Bound to **<prefix> B** and **t ?** by default.

## OPTIONS

- **--popup**, **-p**
    Show the bindings in a read-only `display-popup` reminder instead of stdout.
- **--list**
    Deprecated alias for the default (stdout). Kept for back-compat.
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum bindings             # print every binding to stdout
tum bindings --popup     # pop up a read-only reminder (the t ? binding)
tum bindings | less      # page through it
```

## SEE ALSO

**tum-keymap**(5), **tum**(1)
