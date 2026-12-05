---
title: tum-install
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-install** — copy a `.layout`/`.util` file into the data dir so `tum borrow` finds it

## SYNOPSIS

**tum install** *file* \[**--type** *layout*|*util*\]

**tum install** **-h** | **--help**

## DESCRIPTION

Copy a `.layout` or `.util` file from *file* into the data directory
(`$(DATADIR)/layouts/` or `$(DATADIR)/utils/`), so `tum borrow <name>` finds it
without a manual copy to `~/.config/tum`. The name is the file's basename
without its extension.

**--type** is auto-detected from the file extension (`.layout` → layout,
`.util` → util) when not given. Use `--type` to override or when the extension
is unusual.

The data directory is `TUM_DATA_DIR` if set, else `$PREFIX/share/tum`
(populated by `make install`), else the source tree root. `make install` ships
`examples/dev.layout` as `$(DATADIR)/layouts/dev.layout`.

## OPTIONS

- *file*
    The `.layout` or `.util` file to install (a path).
- **--type** *layout*|*util*
    Force the kind. Auto-detected from the extension when omitted.
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum install ./my.layout            # -> $(DATADIR)/layouts/my.layout
tum install ./my.util              # -> $(DATADIR)/utils/my.util
tum install ./notes.md --type util # unusual extension; force --type
```

## SEE ALSO

**tum-list**(1), **tum-remove**(1), **tum-borrow**(1), **tum**(1)
