---
title: tum-borrow
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-borrow** — attach a utility or layout beside the host pane

## SYNOPSIS

**tum borrow** \[*util*|*layout*\] \[*options*\]

**tum borrow** **--**|**--run** *command* [*args*...]

**tum borrow** **-h** | **--help**

## DESCRIPTION

Attach a utility (or layout) instance beside the current host pane, creating it
first if none exists to reuse. Borrowing moves a pane with `join-pane` /
`move-pane` — the process is moved, not restarted, so its state is preserved.

**Default resolution order** (no **--owned**, no **--run**):

1. An instance already bound to this host is re-shown.
2. Else a hidden instance of this utility is borrowed (the chooser picks if
   several — pool instances are always available, owned instances only to their
   home host).
3. Else a new **pool** instance is created and borrowed.

An orphan whose host is dead counts as hidden here; re-borrowing clears the
dead binding.

**With no argument**, the chooser opens over every utility and layout. Picking
an instantiated one borrows that instance; picking an uninstantiated one creates
and borrows it.

**Borrowing a layout** borrows all its members into the host window at their
declared positions.

**Adhoc form** — with **--** (or **--run**) *command*, **tum borrow** runs an
adhoc pool utility:

- The command and its arguments after the separator run in a new managed pane
  with no `.util` file (`src` is `adhoc`, `home` empty).
- **--run** is a synonym for **--** — `tum borrow --run htop` equals
  `tum borrow -- htop`. (The old ad-hoc `tum run` create path was removed;
  `tum borrow --`/`--run` replaces it.)
- **`tum borrow --new <name>`** is the canonical "force fresh" flag: it creates
  a **fresh named instance** (no reuse) even if a hidden one exists. `--new`
  stays (MERGE-3 reconciliation); the older spellings `--fresh` and `--__fresh`
  were removed as duplicates (exit 2). So `tum borrow --new top` forces a
  brand-new `top`.
- **`tum borrow --run <name>`** (a single argument that names a **defined**
  utility) is the adhoc/command-name path to the same fresh named instance (no
  reuse). `-- <cmd...>` / `--run <cmd...>` where the arg is not a defined
  utility is the adhoc command path (below).
- The utility name is the command's basename, or an explicit name given before
  the separator (`tum borrow logs --run tail -F /var/log/syslog` names it
  `logs`).
- A hidden adhoc pane can be re-borrowed later by its name (`tum borrow htop`
  reuses a hidden adhoc `htop`). There is no per-cwd dedup, so
  `tum borrow --run htop` always creates a fresh pane.

Create-time options take effect only when a new instance is created; a reused
hidden instance keeps its original slot / side / env.

## OPTIONS

- **-f** *file*, **--profile** *file*
    Load the definition from *file* (a `.util` or `.layout`) instead of looking
    it up in `~/.config/tum/`. With no utility name, the name is the file's
    basename. A bare file path as the name (`tum borrow ./my.util`) auto-loads
    too.
- **-t** *key*, **--tag** *key*, **--slot** *key*
    Bind the new pane to flip-tag *key* instead of the file's `slot:`. A tag can
    be any length (a single character like `3`, or a word like `logs`) and must
    be **globally unique** — if another pane already owns *key*, **tum borrow**
    errors instead of silently assigning a different one. Shorthand for
    `--set slot=`*key*; takes precedence if both are given. A `.util` file's
    `slot:` default, by contrast, is a hint: if it is taken, a free slot is
    auto-assigned.
- **-s** *key=value*, **--set** *key=value*
    Override any definition field at create time: `command`, `args`, `cwd`,
    `slot`, `input`, `use-process-env`, or any environment variable. Repeatable.
    Applied after parsing, before input prompting and validation.
- **-p** *side*, **--position** *side*, **--side** *side*
    Create the pane on *side* (`right` | `left` | `top` | `bottom`) instead of
    the default right. Accepts a leading global (`tum --position left borrow top`)
    or a per-command form (`tum borrow top --position left`); both flow through
    one variable. Utilities only; rejected (exit 2) for layouts.
- **--new**
    Force a **fresh named instance** (no reuse): a new pool instance is created
    even if a hidden one already exists. The canonical "force fresh" flag
    (MERGE-3); `--fresh` and `--__fresh` were removed as duplicate spellings
    (exit 2). Combine with **--owned** for a fresh owned instance
    (`tum borrow --owned --new top`).
- **--owned**
    Bind the new instance to the current host (its `home` is this pane), making
    it owned instead of pool. The instance is always created (no reuse), and
    only its home host can flip it in by name. Without **--owned** the instance
    is pool (the default). See **tum-formats**(5) for the full pool-vs-owned model.
    (`--owned --run <name>` is the owned fresh-named form.)
- **--bg**, **--background**, **--hidden**
    Create the instance **hidden** (parked in the stash session) so it
    does **not** appear beside the host — flip it in later with `tum flip`.
    Works for both named utilities and the adhoc form
    (`tum borrow logs --bg`, `tum borrow -- htop --bg`). Rejected (exit 2) for
    layouts (a layout is multiple panes).
- **--session** *name*
    Create the instance directly in the **named stash** *name* — a new
    window in session *name* (created at 200×100 if absent), `@tum-host` empty —
    so it does **not** appear beside the host; `tum flip <util>` brings it in
    later. Like **--bg**, but a user-named lot instead of the default hidden one.
    Reused if a hidden instance already exists (idempotent, same as --bg).
    Refused with **--owned** (an owned instance lives in the host session) and
    for layouts (multiple panes). After: the pane is in session *name*,
    `@tum-session` set to *name*, not visible in the host window.
- **--check-size**
    Warn (to stderr) when the destination pane is smaller than the utility's
    minimum. The minimum comes from the utility's `min-size:` key, then the
    global `@tum-min-pane-size` option. The check is opt-in: with no `min-size:`,
    no `@tum-min-pane-size`, and no `@tum-check-small on`, nothing is checked.
    A utility that declares `min-size:` is warned about even without the flag.
    Skipped for `--bg` (the pane lives in the hidden pool until flipped). See
    **tum-formats**(5).
- **--check-minimum-size**
    Like **--check-size**, but **refuse** instead of warn: exit non-zero and
    close the just-created pane before any state is stamped (leaves no
    `@tum-*` cruft).
- **-i**, **--interactive** (formerly **--preview**, kept as an alias)
    Split an **empty placeholder** pane where the utility would go and run a
    tum-controlled modal loop in it (echo is off for the loop): `hjkl`/`HJKL`
    resize the placeholder, `o`/`i` cycle it to the **left/right** of the
    host and `u`/`d` to the **top/bottom**, **Enter** places the utility at
    the chosen side and geometry — with focus landing on the placed pane —
    and **q** or **Esc** cancels — removing the placeholder and restoring the
    window with no `@tum-*` cruft. State is stamped only on Enter (place),
    never at split. A too-small placeholder or placed pane warns via the #29
    minimum (`min-size:` / `@tum-min-pane-size`). Utilities only (rejected
    for layouts); `--bg` is ignored. See **tum-formats**(5).
- **-P**, **--picker**
    Pop up a picker of every `.util` / `.layout` in the config dir (and, if a
    path argument is given, from that directory too) and load the one you pick.
    `tum borrow --picker` lists the config dir; `tum borrow --picker examples/`
    also lists `examples/`. Also honored as a leading global (`tum -P borrow`).
- **--name** *name*
    Name the instance *name* (used by `tum flip`, `tum close`, `tum ls`). For
    the adhoc form this overrides the default command-basename name
    (`tum borrow --name logs -- htop`).
- **--**, **--run**
    Separator that introduces an adhoc command (see *Adhoc form* above).
    Everything after it is the command and its arguments.
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and
    exit. For bare **tum**, list every subcommand.

Names are validated: the utility name, `--tag` / `--slot`, and `--set` values
reject control characters, `;`, and `=` (which would corrupt the scan) before
they are stamped onto the pane — exit 2 on rejection. (`--session` is also
validated; see the option above.)

## EXAMPLES

```
# Borrow a utility (reuse a hidden instance, else create a pool one):
tum borrow htop

# Open the chooser over every utility and layout:
tum borrow

# Borrow a layout (all members attach at their declared positions):
tum borrow dev

# Adhoc pool utility (no .util file):
tum borrow -- htop
tum borrow --run htop          # --run is a synonym for --

# Name an adhoc utility (so 'tum flip logs' finds it):
tum borrow logs --run tail -F /var/log/syslog

# Bind to a flip-slot (tum flip t toggles it):
tum borrow top --tag t

# Load a .util by path (no install into ~/.config/tum):
tum borrow -f ./my.util

# Override definition fields at create time:
tum borrow logs --set args='-n 500 -f /var/log/syslog'
tum borrow htop --position left --set args=-C 5

# Create hidden (--bg): the utility does NOT appear; flip it in later:
tum borrow logs --bg
tum borrow -- htop --bg

# Borrow into a NAMED stash: a new window is created in session
# 'monitoring' (lot ensured), @tum-host empty — the pane is NOT visible in the
# current window; `tum flip top` brings it beside a host later. Like --bg, but a
# user-named lot. --owned is refused (owned lives in the host session).
tum borrow top --session monitoring

# Refuse a too-small destination (min-size: in the .util, or @tum-min-pane-size):
tum borrow top --check-minimum-size
# Warn instead of refuse (--check-size), or set @tum-check-small on globally:
tum borrow top --check-size

# Place interactively: resize the empty placeholder (hjkl/HJKL), cycle its
# side (o/i = left/right, u/d = top/bottom), Enter to place (focus lands on
# the placed pane), q/Esc to cancel and restore the window:
tum borrow top --interactive     # -i; --preview is the legacy alias

# Force a fresh named instance (no reuse) even if a hidden one exists:
tum borrow --new top
tum borrow --owned --new top   # fresh + owned (bound to this host)

# Pick a definition from the config dir via the picker:
tum borrow --picker
```

## SEE ALSO

**tum-flip**(1), **tum-close**(1),
**tum-formats**(5), **tum-keymap**(5), **tmux**(1)
