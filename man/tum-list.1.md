---
title: tum-list
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-list** — list installed layouts and utils

## SYNOPSIS

**tum list** \[**--type** *layout*|*util*\]

**tum list** **-h** | **--help**

## DESCRIPTION

List every layout and util installed under the data directory
(`$(DATADIR)/layouts/` and `$(DATADIR)/utils/`). Each row shows the **name**, the
**kind** (layout/util), and a one-line summary (the first non-comment line of
the file).

With **--type**, list only one kind. With no **--type**, list both.

The data directory is `TUM_DATA_DIR` if set, else `$PREFIX/share/tum`
(populated by `make install`), else the source tree root.

This is distinct from **tum ls**(1), which lists live panes.

## OPTIONS

- **--type** *layout*|*util*
    List only layouts or only utils. Both are listed when omitted.
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum list                 # every installed layout + util
tum list --type layout   # only layouts
tum list --type util     # only utils
```

## SEE ALSO

**tum-install**(1), **tum-remove**(1), **tum-ls**(1), **tum**(1)
