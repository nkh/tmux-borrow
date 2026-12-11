---
title: tum-hide
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-hide** — stash a shown pane (the inverse of borrow)

## SYNOPSIS

**tum hide** \[*tag*|*pane-id*\] \[**--lot** *stash*\] \[*options*\]

**tum hide** **-h** | **--help**

## DESCRIPTION

Park a shown managed pane into its stash, capturing its geometry and side, without destroying it. `hide` is the clean, scriptable inverse of `borrow`: `borrow` brings a utility beside a host (create + show); `hide` moves it back to the stash. At the primitive level it is `tum move --from <target> --to-lot <stash> --keep`.

Idempotent (ensure-hidden): a pane already stashed is a no-op, mirroring how `tum complete` is ensure-visible. `tum flip` stays the interactive toggle (it hides *or* shows by direction); `hide` is the explicit, deterministic park that scripts and the MCP layer compose from.

The target is resolved as: the global **--pane**/**--pane-id**; a pane id (`%N`); a tag (exact `@tum-slot` or `@tum-util`, picker if several); or the context-aware default (the focused managed pane, else the host's single shown).

Output is tty-aware: the pane id is printed when stdout is a pipe (a script, `$()`) and silent in an interactive terminal. **--print-pane-id** forces it on; **--quiet** suppresses it.

## OPTIONS

- *tag*|*pane-id*
    The pane to stash: a tag (exact `@tum-slot` or `@tum-util`) or a pane id (`%N`).
- **--from** *pane*, **--from-tag** *tag*
    Explicit source forms (equivalent to passing the tag/pane-id positionally).
- **--lot** *stash*, **--to-lot** *stash*
    Stash into this named stash session (created if absent). The default is the pane's own `@tum-session`, then the default hidden stash.
- **--keep**
    Round-trip safe (the default): the pane stays managed and can be brought back with `tum borrow`/`tum move`.
- **--no-focus**
    `hide` never focuses; accepted for parity with `move`.
- **--print-pane-id**
    Always print the stashed pane's id.
- **--json**
    Print `{"pane":"%N"}` instead of the bare id.
- **--quiet**
    Suppress the pane-id output entirely.
- **--pane** *index*, **--pane-id** *%id*
    Act on this pane (the global form; an index is resolved to an id).
- **--session** *name*
    Stash into this named stash (a global form of **--lot**).
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
# Stash the 'logs' utility into the 'monitoring' lot, print its id
tum hide logs --lot monitoring --print-pane-id

# Stash the focused pane (context-aware)
tum hide

# Stash an explicit pane by id
tum hide --pane-id %5

# Scripting: capture the id of the pane you just stashed
P=$(tum hide logs --lot monitoring)
# ...later, bring it back beside host %17
tum move --from "$P" --to %17 --side right
```

## SEE ALSO

**tum-borrow**(1), **tum-move**(1), **tum-flip**(1), **tum-complete**(1), **tum**(1), **tmux**(1)
