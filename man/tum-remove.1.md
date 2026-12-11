---
title: tum-remove
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-remove** — remove an installed layout or util by name

## SYNOPSIS

**tum remove** *name* \[**--type** *layout*|*util*\]

**tum remove** **-h** | **--help**

## DESCRIPTION

Remove an installed layout or util from the data directory
(`$(DATADIR)/layouts/<name>.layout` or `$(DATADIR)/utils/<name>.util`) by name.

If *name* matches **both** a layout and a util, **--type** is required to
disambiguate; otherwise `tum remove` errors. With **--type**, only that kind is
considered (no ambiguity error).

The data directory is `TUM_DATA_DIR` if set, else `$PREFIX/share/tum`
(populated by `make install`), else the source tree root.

## OPTIONS

- *name*
    The name (basename without extension) of the layout or util to remove.
- **--type** *layout*|*util*
    Consider only that kind. Required when *name* is both a layout and a util.
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum remove my                  # remove 'my' (errors if both a layout and a util)
tum remove my --type layout    # remove only the layout 'my'
tum remove my --type util      # remove only the util 'my'
```

## SEE ALSO

**tum-install**(1), **tum-list**(1), **tum**(1)
