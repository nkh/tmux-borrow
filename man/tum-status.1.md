---
title: tum-status
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-status** — emit status-bar glyphs for a pane

## SYNOPSIS

**tum status** [*pane_id*]

**tum status** **--bar**

**tum status** **-h** | **--help**

## DESCRIPTION

**tum status** emits the glyph string for a pane, for use in the tmux status bar (tmux interpolates `#{pane_id}` into `#(tum status #{pane_id})`). A host pane shows the host glyph (default `÷`, configurable via `@tum-host-glyph`) when a utility is **parked (hidden)** for it — a reminder that something can be flipped back; a shown utility is visible beside you already, so it does not trigger a glyph (this is the inverse of the borrowed-pane case). A borrowed pane always shows the borrowed glyph (default `§`, via `@tum-borrowed-glyph`) plus the utility name; an orphan shows a `!` prefix.

With **--bar**, **tum status** prints an aggregate `"<glyph> <live>/<orphan>/<detached>"` across every managed pane (live = shown with an alive host, orphan = host dead, detached = hidden or on the push stack), for `status-right`. It is read-only — it never reaps panes; use **tum check --dead** for that.

Both glyphs are configurable through the `@tum-*` static options; see **tum-formats**(5).

## OPTIONS

- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum status                # state word for the current/target pane (shown/hidden/pushed/orphan)
tum status %5             # state word for the explicit pane %5
tum status --bar          # aggregate bar across every managed pane (for status-right)
# in tmux.conf:  set -g status-right '#(tum status #{pane_id})'
# or an aggregate bar:  set -g status-right '#(tum status --bar)'
# bound to  t g s  in the shipped tum-bindings.conf
```

## SEE ALSO

**tum-ls**(1), **tum-check**(1), **tum-formats**(5), **tmux**(1)
