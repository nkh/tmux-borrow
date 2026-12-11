---
title: tum-restore
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-restore** — rebuild a window from a `tum save --window` snapshot

## SYNOPSIS

**tum restore** *file* \[**--session** *name*\]

**tum restore** **-h** | **--help**

## DESCRIPTION

Rebuild a window saved by **tum save --window**. Reads the JSON snapshot, creates
a fresh tmux session, splits its first window per the reconstructed tree
(`split-window -h`/`-v -l`, with the size set to the new pane's share so the
halves are not swapped), and stamps each pane's recorded `@tum-*` state so the
restored utilities are managed again (`tum ls`, `tum flip`, etc. work on them).

Prints the new session's name on stdout. The engine is native to each port
(`lib/tree.sh` in Bash, the `_tree_*` subs in `bin/tum.pl`); no Python runs in
the runtime path.

## OPTIONS

*file*
:   the JSON snapshot to restore (required).

**--session** *name*
:   name the new session *name* instead of the default `tum-restore-<pid>`.

**-h**, **--help**
:   print a short usage line.

## EXAMPLES

```
tum restore win.json                 # rebuild the window in a fresh tum-restore-<pid> session
tum restore win.json --session dev   # rebuild it in a session named 'dev': every pane lands there,
                                      # stamped with its recorded @tum-* state (managed again)
tum restore win.json --session mon3  # name the session 'mon3'; its panes are flippable/listable as usual
```

## SEE ALSO

**tum-save**(1).
