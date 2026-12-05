---
title: tum-config
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-config** — schema view + get/set persistent tum options, with a config file

## SYNOPSIS

**tum config** \[**--schema**\]

**tum config** *key* \[*value*\]

**tum config** **--load**

**tum config** **--init**

**tum config** **-h** | **--help**

## DESCRIPTION

Inspect or change tum's persistent options, stored as `@tum-*` global tmux user
options (visible to every tum call on the same server) and mirrored to a config
file at `$XDG_CONFIG_HOME/tum/config` (or `~/.config/tum/config`).

With no argument (or **--schema**), print the full schema: every known key, its
current value (or `(unset)`), its default, and whether it is **honored**. With
one argument, print that option's value (exit 1 if unset). With two arguments,
set `@tum-<key>` to *value* live AND persist it to the config file. The
`tum config: @tum-<key>=<value> (live; saved to …)` confirmation is printed only
with **-v** (or when `@tum-verbose` is on); the set itself is silent by default.

The config file is **auto-loaded** at the start of every `tum` call (re-read
only when its mtime changes), so edits take effect immediately — no `--load`
needed. **--load** is kept for explicit re-reads (e.g. after a server restart,
since the live `@tum-*` options do not survive a restart but the file does).

**--load** re-reads the config file into `@tum-*` (use after a tmux server
restart, since the live options do not survive a restart but the file does).
**--init** writes a commented default config file (refuses to overwrite an
existing one).

Known keys (every key is stored as the global tmux option `@tum-<key>`):

**popup**
:   Default `on` — honored. Whether the command / bindings menus
    open as a tmux popup.

**popup-size**
:   Default `80x60` — honored. Popup geometry `WxH`. Override per call via
    `--popup-size`, the `TUM_POPUP_SIZE` env var, or this config key.

**picker**
:   Default: tpick on `PATH` — honored. The picker binary used for choosers.
    Defaults to `tpick`; tum auto-defaults to `tpick` on `PATH` when unset, so
    installing tpick gives popups with zero config.

**chooser**
:   Default: (internal) — honored. Legacy alias for the picker binary; `picker`
    is preferred.

**host-glyph**
:   Default `÷` — honored. The glyph **tum status** prints beside a **host**
    pane.

**borrowed-glyph**
:   Default `§` — honored. The glyph **tum status** prints for a **borrowed**
    pane.

**color**
:   Default `auto` — honored. `always` | `auto` | `never` — the colored State
    column in `tum ls`.

**common-commands**
:   Default: (all) — honored. A comma-separated list that filters the no-args
    index + completion to a subset.

**default-position**
:   Default `right` — honored. The default side (`right` | `left` | `top` |
    `bottom`) a new utility pane is created on when **--position** is not given.
    Read at create time, so edits take effect on the next borrow.

**hidden-session**
:   Default `tum-hidden` — honored. The stash session name (where hidden
    utilities are parked). Read by `tum_hidden_session`; change it to keep parked
    utilities in a differently-named lot.

**verbose**
:   Default `off` — honored. The persistent form of `-v`: set `on` to narrate
    every result (print the pane id even at a tty).

(`completion` is not a config key: shell completion is installed by
`make install` and sourced from your shell rc — it is not a runtime
`@tum-*` toggle.)

Unknown `@tum-*` keys are allowed too (shown as `custom` in the schema).

## OPTIONS

- **--schema**, **--list**
    Print the full schema table (the default; accepted for parity).
- **--load**
    Re-read the config file into `@tum-*` globals (after a server restart).
- **--init**
    Write a commented default config file (refuses to overwrite an existing one).
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
tum config                            # list every @tum-* option
tum config popup-size                 # show the current popup size
tum config popup-size 90x80           # set the picker popup size (honored)
tum config picker /usr/local/bin/tpick  # override the picker binary
# tum config default-position left    # (documented but not yet honored — no-op)
```

## SEE ALSO

**tum**(1), **tum-formats**(5)
