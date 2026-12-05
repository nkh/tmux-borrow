---
title: tum-swap
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-swap** — exchange the focused utility with a hidden one, preserving its place

## SYNOPSIS

**tum swap** [**--session** *name*]

**tum swap** *name*|*slot*

**tum swap** *out* *in*

**tum swap** **-h** | **--help**

## DESCRIPTION

**tum swap** takes zero, one, or two arguments. With **no argument**, the
focused utility is swapped out and the incoming is picked from every hidden
pane. With **one argument** (*name* or *slot*), the focused utility is swapped
out and that hidden pane is brought in. With **two arguments** (*out* *in*),
the shown managed pane *out* (by name or slot) is swapped out and the hidden
pane *in* (by name or slot) is brought in — the outgoing need not be the
focused pane.

The swap preserves the outgoing pane's exact place. The outgoing is parked (its
geometry and side are captured first), and the hidden target is brought back
beside the outgoing's parent on the same side, then resized to the captured
geometry — so the incoming pane lands in the same spot the outgoing occupied.
This is unlike **tum flip**, which only hides or shows beside the host.

The focused pane cannot be the host itself (the host is never parked); if the
host is focused, **tum swap** errors and suggests **tum flip** to bring a hidden
pane in without parking anything.

The target is a hidden reusable pane — a pool utility or one owned by this host,
not on the push stack — matched by **name** or by a single-character **slot**
(`0`-`9`, `a`-`z`). If several hidden instances match, the chooser picks one. If
no hidden instance matches, **tum swap** exits non-zero and changes nothing.

The main use is the swap-to-shell fallback: a utility pane that has no standard
input (so a `read` cannot run in it) is swapped out for a shell, the `read`
runs in the shell that takes its place, and the utility is swapped back — all
without losing the pane's position or size.

On a failure after the outgoing pane has been parked, **tum swap** rolls back:
the outgoing pane is brought back to its place and the incoming one is parked,
restoring the pre-swap state.

## OPTIONS

- **--picker**, **-P**
    Use the chooser even when only the implicit pick would otherwise apply (kept
    for consistency with **tum flip**; honored when several hidden instances
    match).
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **--session** *name*
    Ensure the named stash exists (created at 200×100 if absent), then
    swap. swap still picks the incoming pane from hidden panes in **any** lot —
    it does not re-scope to one session; see **tum-session**(7). After: the
    outgoing pane is parked (its place captured), and the incoming hidden pane
    is brought back into that exact spot on the same side and size; *name* is
    guaranteed to exist.
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit.

## EXAMPLES

```
tum swap                    # park the focused utility, pick the incoming from hidden panes
tum swap logs               # park the focused utility, bring a hidden `logs` into its place
tum swap 2                  # same, but target the hidden pane in slot 2
tum swap beta alpha         # park the shown `beta`, bring the hidden `alpha` in (named out + in)
tum swap logs --session dbg # ensure lot 'dbg' exists, then swap: park the focused pane, bring hidden 'logs' into its place
```

## SEE ALSO

**tum-flip**(1), **tum-borrow**(1), **tum**(1)
