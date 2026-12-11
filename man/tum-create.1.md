---
title: tum-create
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-create** — the creation primitive: make a new pane running a command, beside a host or parked in a stash

## SYNOPSIS

**tum create** \[*util*\] \[*options*\]

**tum create** **--**|**--run** *command* \[*args*...\]

**tum create** **-h** | **--help**

## DESCRIPTION

Make a new pane running a command. This is the core creation primitive the user-facing commands compose from: `borrow`'s create half, `complete`'s create half, `toggle`'s create step, and `restore` (N creates from a saved layout). Always creates a fresh instance (no reuse) — to reuse or show an existing instance, use `tum borrow` or `tum move`.

With **--run** (or **--**) the command runs as an adhoc utility (no `.util` file); with a *util* name (or **--util**) a defined utility (or layout) is created. **--park** *stash* (or **--bg**) creates the pane directly in a stash session, hidden, with no host split — this is `tum borrow --bg`/`--session` at the primitive level. **--to** *host* targets a specific host pane; the default is the focused pane.

Output is tty-aware: the new pane's id is printed when stdout is a pipe (a script, `$()`) and silent in an interactive terminal, so it is available to scripts without disturbing the terminal. **--print-pane-id** forces it on; **--quiet** suppresses it.

## OPTIONS

- **--** *command* \[*args*...\], **--run** *command* \[*args*...\]
    Run *command* as an adhoc utility (no `.util` file). The utility name is the command's basename, or an explicit **--name**.
- *util*, **--util** *name*
    Create a defined utility (or layout) by name.
- **--name** *name*
    Name the adhoc instance *name* (used by `tum flip`, `tum hide`, `tum ls`).
- **--to** *host*, **--to-current**
    Create beside this host pane. **--to-current** (the default) uses the focused pane.
- **--side** *side*, **--position** *side*
    Create on this side (`right` | `left` | `top` | `bottom`).
- **--size** *WxH*|*W%xH%*|*N*
    Resize the new pane at creation.
- **--park** *stash*
    Create directly in stash *stash* (hidden, `@tum-host` empty). Flip it in later with `tum flip` or `tum move`.
- **--bg**, **--background**, **--hidden**
    Create directly in the default stash (hidden). Like **--park** without a name.
- **--owned** / **--pool**
    Bind the instance's home to the host (owned — only that host can flip it back) or leave it reusable by any host (pool, the default).
- **--new**
    Force a fresh instance (no reuse). `create` always creates fresh; accepted for parity with `borrow`.
- **-t** *key*, **--tag** *key*, **--slot** *key*
    Bind the new pane to flip-tag *key* (globally unique).
- **-s** *key=value*, **--set** *key=value*
    Override a definition field at create time (repeatable).
- **-f** *file*, **--profile** *file*
    Load the definition from *file* (a `.util` or `.layout`).
- **--focus** / **--no-focus**
    Whether the new pane takes focus.
- **--check-size** / **--check-minimum-size**
    Warn (or refuse) when the destination pane is smaller than the utility's minimum.
- **--print-pane-id**
    Always print the new pane's id.
- **--json**
    Print `{"pane":"%N"}` instead of the bare id.
- **--quiet**
    Suppress the pane-id output entirely.
- **--session** *name*
    Create directly in this named stash (a global form of **--park**).
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
# Create htop beside host %17 on the right at 80x24, print its pane id
tum create --run htop --to %17 --side right --size 80x24 --print-pane-id

# Create the 'logs' utility directly parked in the 'monitoring' stash
tum create --util logs --park monitoring

# Adhoc, owned, fresh
tum create --run htop --owned --to-current --print-pane-id

# Scripting: capture the id of the pane you just created
P=$(tum create --run 'tail -F /var/log/syslog' --name logs --to %17)
tmux select-pane -t "$P" -T 'syslog'
```

## SEE ALSO

**tum-borrow**(1), **tum-move**(1), **tum-query**(1), **tum-restore**(1), **tum**(1), **tmux**(1)
