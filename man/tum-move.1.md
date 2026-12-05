---
title: tum-move
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-move** — the movement/sizing primitive: relocate a pane to a host, a stash, a window, or destroy it

## SYNOPSIS

**tum move** **--from** *pane*|*tag* **--to** *host*|**--to-lot** *stash*|**--to-window** *win*|**--purge** [*options*]

**tum move** **-h** | **--help**

## DESCRIPTION

Relocate an existing pane. This is the core movement primitive the user-facing commands compose from: `hide` is `move --to-lot`, `close` is `move --purge`, `break` is `move --to-window --consume`, `swap` is two moves, and `flip` picks the direction. The pane is moved with tmux's `join-pane`/`move-pane` (the process is preserved, never restarted). Geometry is captured on the way out and restored on the way in; **--size** and **--side** override the sticky values at placement.

The source is resolved in this order: an explicit **--from** pane id; **--from-tag** (exact `@tum-slot` or `@tum-util`); the global **--pane**/**--pane-id**; or the context-aware default (the focused managed pane, else the host's single shown).

Output is tty-aware: the moved pane's id is printed when stdout is a pipe (a script, `$()`) and silent in an interactive terminal, so it is available to scripts without disturbing the terminal. **--print-pane-id** forces it on; **--quiet** suppresses it.

## OPTIONS

- **--from** *pane*
    Move this exact pane (`%N`). Any pane, not required to be tum-managed.
- **--from-tag** *tag*, **--from-slot** *tag*
    Move the pane whose `@tum-slot` or `@tum-util` equals *tag* (exact). Several matches open the picker unless **--exact** is given.
- **--from-current**
    Move the focused pane (the default when no source is given).
- **--to** *host*, **--to-current**
    Show the pane beside this host pane (join-pane), restoring its sticky geometry. **--to-current** uses the focused pane as the host.
- **--to-lot** *stash*, **--lot** *stash*
    Stash the pane into the named stash session (hide): capture geometry, clear `@tum-host`. The stash is created if absent.
- **--to-window** *win*
    Break the pane into its own window (`break-pane`). With **--consume**, its tum state is wiped (it becomes an ordinary tmux window, like `tum break`).
- **--purge**
    Destroy the pane (`kill-pane`) instead of relocating. This is `tum close` at the primitive level.
- **--side** *side*, **--position** *side*
    Rejoin the host on this side (`right` | `left` | `top` | `bottom`), overriding the sticky position.
- **--size** *WxH*|*W%xH%*|*N*
    Resize the pane at placement, overriding the sticky geometry.
- **--keep**
    Round-trip safe (the default): the source stays managed and can be brought back.
- **--consume**
    One-way: clear the source's binding after the move (used by `break`).
- **--capture-geometry**
    Record side and size on the way out. `tum_park` already does this; accepted for parity with the create/show path.
- **--focus** / **--no-focus**
    Whether the moved pane takes focus. Scripts want **--no-focus**.
- **--exact**
    Reject an ambiguous source match instead of opening the picker.
- **--session** *name*
    With no **--to**/**--to-lot**, stash the pane into this named lot (a shorthand for **--to-lot**).
- **--print-pane-id**
    Always print the moved pane's id (overrides the tty-aware default).
- **--json**
    Print `{"pane":"%N"}` instead of the bare id.
- **--quiet**
    Suppress the pane-id output entirely.
- **--pane** *index*, **--pane-id** *%id*
    Act on this pane (the global form; an index is resolved to an id). Equivalent to **--from**.
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
# Bring the 'logs' utility beside host %17 on the right at 80x24
tum move --from-tag logs --to %17 --side right --size 80x24 --print-pane-id

# Stash pane %5 into the 'monitoring' lot (the inverse of borrow)
tum move --from %5 --to-lot monitoring

# Break the focused borrowed pane into its own window, unmanaged
tum move --from-current --to-window mywin --consume

# Destroy a pane (this is `tum close` at the primitive level)
tum move --from %5 --purge

# Scripting: capture the id of the pane you just moved
P=$(tum move --from-tag logs --to %17 --side right)
tmux resize-pane -t "$P" -x 100
```

## SEE ALSO

**tum-borrow**(1), **tum-hide**(1), **tum-create**(1), **tum-close**(1), **tum-break**(1), **tum**(1), **tmux**(1)
