---
title: tum-adopt
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-adopt** — adopt the current pane as a utility (anonymous or named)

## SYNOPSIS

**tum adopt** [*name*] [**--hide**] [**-o** *path*] [**--session** *name*] [**--pane** *index*|**--pane-id** *%id*]

**tum adopt** **--others** | **--window** [**--hide**] [**--session** *name*] [**--pane** *index*|**--pane-id** *%id*]

**tum adopt** **-h** | **--help**

## DESCRIPTION

Adopt the current tmux pane (or, with **--pane** *index* / **--pane-id** *%id*, a specific pane in the current window) as a managed utility. With no name, the adopt is **anonymous**: the pane is tagged `src=adopted-anon`, given an auto-generated utility name, and becomes borrowable, hideable, and closeable like any utility. No file is written; close it and it is gone, and it cannot survive a server restart.

With a *name*, the adopt is **named**: command, arguments, working directory, and environment are captured at maximum fidelity from `/proc/$pid/` and written to a `<name>.util` definition file (`src=adopted-named`). Thereafter it is a normal, editable utility, available in any session. The captured file is meant to be hand-edited to refine.

With **--others** (or its older alias **--window**), every OTHER pane in the current window (not the focused one) is adopted as a managed layout group sharing one group slot (`src=adopted-window`); the focused pane stays unmanaged as the anchor. `tum flip <group-slot>` then hides/shows the whole set as a unit. Already-managed panes are skipped. The group slot is printed on stdout; the `adopted N pane(s) as group slot <X>` confirmation (on stderr) is printed only with **-v** (or when `@tum-verbose` is on).

**--hide** parks the adopted pane(s) into the hidden session immediately, so the adoption lands hidden rather than shown beside the host. It uses the same parking primitive (`tum_park`) as `tum borrow --hidden` / `tum borrow --bg`, and works for the single-pane adopt and for **--others** (every member is parked). A hidden adopted utility is flipped back in later with `tum flip <slot>`.

**-o** *path* / **--output** *path* writes the captured `.util` definition to *path* instead of the default `$XDG_CONFIG_HOME/tum/<name>.util` (or `~/.config/tum/<name>.util`). If no *name* is given, the utility name is derived from the path's basename with any `.util` suffix stripped, so `tum adopt -o ./editor.util` names the utility `editor` and writes `./editor.util`. It only applies to a named adopt (the anonymous form writes no file).

Named adopt needs Linux for `/proc/$pid/` capture; anonymous adopt and every other command work anywhere tmux does. PID is read ephemerally at adopt time only — it is never stored as a binding key.

## OPTIONS

- **--others**, **--window**
    Adopt every OTHER pane in the current window (not the focused one) as a managed layout group sharing one group slot. `--others` is the current name; `--window` is kept as an alias.
- **--hide**
    Park the adopted pane(s) hidden on adoption (single pane, or every member with **--others**). The pane is flipped back later with `tum flip <slot>`.
- **-o** *path*, **--output** *path*
    Write the `.util` definition to *path* (named adopt only). With no *name*, the utility name is derived from the basename of *path* (`.util` stripped).
- **--session** *name*
    Adopt the pane **into the named stash** *name*: the pane is moved into
    session *name* (created at 200×100 if absent) and parked there — it leaves
    the current window and lives hidden in *name*, like **--hide** but a
    user-named lot instead of the default hidden one. Flip it back with
    `tum flip <slot>`. With **--others**, every member is parked into *name*.
    After: the adopted pane is in session *name*, `@tum-host` empty, `@tum-session`
    set to *name*; it is no longer visible in the host window.
- **--pane** *index*
    Adopt the pane at this 0-based index in the current window (the `N:` from
    `tmux list-panes`) instead of the focused one; resolved to an id via
    `list-panes` (out of range exits 2). The target must be **unmanaged**
    (adopt targets an ordinary pane; every other `--pane`-aware command acts on
    managed panes). Mutually exclusive with **--others**. Combine with
    **--hide** (park it hidden) or **--session** (park it in a named lot). After:
    the pane at that index is adopted (and parked if **--hide**/**--session**).
- **--pane-id** *%id*
    Adopt the pane with this exact tmux id (e.g. `%5`). Same semantics as
    **--pane** *index*; use the id for a stable target (the id does not change
    when panes are added/removed/reordered).
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum adopt                  # anonymous: temporary, not saved
tum adopt prod-db          # named: captures cmd/args/cwd/env to prod-db.util
tum adopt --hide db        # named db, but parked hidden right away
tum adopt -o ./editor.util # named "editor" (from basename), written to ./editor.util
tum adopt --others         # adopt the window's other panes as a flip-flop group
tum adopt --others --hide  # ...and park every member hidden
tum adopt db --session monitoring   # adopt 'db' into lot 'monitoring': it leaves this window,
                                     # lives hidden in session 'monitoring'; `tum flip db` brings it back
tum adopt --pane 1 db               # adopt the pane at index 1 in this window, named 'db'
tum adopt --pane-id %7 --hide       # adopt pane %7 and park it hidden right away
```

## SEE ALSO

**tum-borrow**(1), **tum-formats**(5), **tmux**(1)
