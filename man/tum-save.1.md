---
title: tum-save
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-save** — snapshot every managed pane (layout-format or JSON)

## SYNOPSIS

**tum save** \[**--json**|**-j**\] \[**-o** *path*\] \[**--window** [*id*]\]

**tum save** **-h** | **--help**

## DESCRIPTION

Write a snapshot of every managed pane across all stash sessions and host
windows. The default output is a series of **layout-format** fragments (one
block per session), each copy-pasteable into a `.layout` file. With **--json**,
the output is a JSON array of records for machine parsing. With **--window**,
the snapshot is the **current window's pane tree** (a nested-tree
reconstruction), written as a restorable JSON that
**tum restore** replays — this is the window-tree mode (the old
alias for `tum save --window`).

Each record includes: **session**, **pane** id, **util**ity name, **namespace**,
**command** (the running process), **visible** (true/false), **host**, **slot**,
**geometry**, and **src** (defined / adhoc / adopted-*).

In layout-format, each session is a comment header followed by member lines:

    # session: tum-hidden
    # pane=%5 host=%2 slot=1 src=defined visible=yes command=sleep
    top: anchor=%2, side=right, size=80x24

## OPTIONS

- **--json**, **-j**
    Emit a JSON array of records instead of layout-format fragments.
- **--window** [*id*]
    Snapshot the current window's pane tree (a nested-tree reconstruction) as a
    restorable JSON, instead of the flat per-session snapshot. *id* defaults to
    the current window. `tum restore` replays a `--window` snapshot. (This
    window-tree mode; `tum save-window` is gone.)
- **-o** *path*
    Write to *path* instead of stdout. With **--window -o** *path*, the
    `saved window <id> -> <path>` confirmation (on stderr) is printed only with
    **-v** (or when `@tum-verbose` is on); the write itself is silent by default.
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum save                   # layout-format snapshot to stdout
tum save --json | jq .     # machine-readable snapshot, validated with jq
tum save -o snap.layout    # write a fragment file to paste into a layout
tum save --window -o win.json   # current window's pane tree (restorable)
```

## SEE ALSO

**tum-ls**(1), **tum-formats**(5), **tum**(1)
