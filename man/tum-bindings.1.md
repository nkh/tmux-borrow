---
title: tum-bindings
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-bindings** — list the tum key bindings registered on this server (live); **--reference** shows the project's suggested keymap

## SYNOPSIS

**tum bindings** \[**--popup**|**-p**\] \[**--reference**|**-r**\]

**tum bindings** **-h** | **--help**

## DESCRIPTION

There are two listings, and they are different on purpose:

- **tum bindings** (default) is **live**: every tum binding *actually
  registered on this tmux server*, read from `tmux list-keys` — the keys
  you can press right now. Nothing is assumed.
- **tum bindings --reference** is the project's **suggested** keymap: the
  shipped `tum-bindings.tsv`/`tum-bindings.conf`, complete and big. It is
  a reference, not a state — none of it is registered until you make it
  so.

The suggested map binds every tum verb; not everyone wants all of it, and
not at those exact keys. That is the point of the split: register what you
want, and the default listing shows *your* server's truth — anything you
rekeyed or added shows under "registered but not in the suggested keymap"
with its actual command; anything you dropped simply is not listed.

Both views render the same way, grouped by entry path (direct `<prefix>`
bindings, then everything after `<prefix> t`, then the sub-tables), each
row showing the *key*, what it *does*, and the **tum** command it runs
(when it runs one) — description first. When nothing is registered, the
live view says so and points at the registration script.

It is read-only: it never runs a binding. Pipe the output into a pager if you want:

    tum bindings | less

**--popup** (or **-p**) wraps either view in a read-only `tmux
display-popup` — a quick reminder of what each key does; press Enter to
close. Headless (no attached client) or no `display-popup` available: it
falls back to stdout so the list still shows.

Bound to **<prefix> B** and **t ?** — in the suggested keymap.

## REGISTERING (THE SHORT STORY)

`tum bindings` never changes anything. Registration is deliberate, via
**tum-register-bindings** (installed next to `tum`):

```
tum-register-bindings              # menu: take defaults / copy & edit / own file
tum-register-bindings --defaults   # register the shipped keymap as-is
tum-register-bindings --copy       # copy it to ~/.config/tum/, edit, register
tum-register-bindings --file F      # register a keymap file you already have
tum-register-bindings --unregister # remove every tum binding from this server
```

Registration is `tmux source-file`: immediate, this server only, reversible
with `--unregister`. To make it permanent, add the `source-file` line the
script prints to your `tmux.conf` (or rerun with `--permanent` to append
it). See **tum-keymap**(5) for the full story.

## OPTIONS

- **--reference**, **-r**
    Show the project's *suggested* keymap instead of the live listing.
- **--popup**, **-p**
    Show either view in a read-only `display-popup` reminder instead of stdout.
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
tum bindings                 # what is really registered on this server
tum bindings --reference     # what the project suggests (the full keymap)
tum bindings --popup         # the live listing in a read-only popup
tum-register-bindings        # choose: take defaults / copy & edit / own file
```

## SEE ALSO

**tum-keymap**(5), **tum**(1)
