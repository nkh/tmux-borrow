---
title: tum-check
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-check** — list orphans; `--cleanup` re-homes them, `--dead` reaps exited panes

## SYNOPSIS

**tum check** \[**--cleanup**|**--dead**\]

**tum check** **-h** | **--help**

## DESCRIPTION

List orphans — managed panes whose `host` points at a pane id that is no longer in `list-panes -a` (the host pane died but the utility pane is still alive). Orphans are marked `!` and left in place; there is no auto-action and no proactive hook on pane death.

Detection is lazy: it happens when you run `tum check` (or `tum ls`), not when the host dies.

With no flag, `tum check` is the read-only report:

**Output**: silent when clean (prints nothing, exit 0); prints one line per
orphan and exits 1 when any are found. Scripts read the exit code.

**--cleanup** re-homes orphans: each orphan is moved to the hidden session and
its `host` cleared (the utility is preserved and reusable). This is what
`tum cleanup --orphans` used to do.

**--dead** reaps panes whose command has exited (remain-on-exit), honoring the
exit policy (`keep` is never auto-reaped; `keep:failed` is reaped only on a clean
exit; `close`/`shell` are reaped). This is what `tum cleanup --dead` used to do.

`--hidden` is gone — the ability to remove parked hidden utilities from the CLI is
removed (use `tum close` to remove hidden utilities). The `tum cleanup` command
is gone (MERGE-1).

## OPTIONS

- **--cleanup**
    Re-home orphans to the hidden session (host cleared, utility preserved).
- **--dead**
    Kill exited panes, honoring the exit policy.
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum check                # silent if clean; lists orphans (exit 1) if any
tum check --cleanup      # re-home orphans to the hidden session
tum check --dead         # reap exited panes (remain-on-exit), per exit policy
# bound to  t g c  in the shipped tum-bindings.conf
```

## SEE ALSO

**tum-ls**(1), **tum-borrow**(1), **tum-close**(1), **tmux**(1)
