---
title: tum-session
section: 7
header: tmux-borrow Manual
---

## NAME

**tum-session** — overview: the tmux sessions tum uses, and what `--session` scopes

## DESCRIPTION

tum stores every parked (hidden) utility pane in dedicated **stash
sessions** rather than destroying it, so `tum flip` can bring the same process
back. Three session roles exist:

- **The default session** — where you work. Your host panes live here, and shown
  borrowed utilities attach beside them. Most tum commands operate here.
- **The stash session** — named `tum-hidden` by default (configurable in
  principle via the `hidden-session` config key, though the runtime currently
  derives it internally). Every hidden utility is moved here with
  `tmux move-pane` and rejoins your window with `tmux join-pane` when flipped
  back. Each managed pane records its lot in `@tum-session` (see
  **tum-formats**(5)). `tum check --cleanup`/`--dead` reaps orphan/dead panes from it.
- **Per-host toggle sessions** — `tum-toggle-<host>`, one per host that has used
  **tum toggle**. A toggle side-pane parks in its host's toggle lot, separate
  from the shared pool, so **tum flip** (which scans the pool) leaves it alone
  and only **tum toggle** cycles it.

## THE `--session` FLAG

`--session` *name* is a **global** option: it may appear before or after the
command (`tum --session X borrow top` == `tum borrow top --session X`), and a
literal `--` ends option parsing. It names a **stash session** *name*;
tum ensures the lot exists (created at 200×100, tagged `@tum-managed`) if it
does not. The pane commands that place or move a pane act on it directly:

- **tum borrow** *util* **--session** *name* — create the utility as a new
  window in session *name*, `@tum-host` empty (hidden there); `tum flip` later
  brings it to a host. Refuses **--owned** (owned lives in the host session) and
  layouts (multiple panes).
- **tum adopt** **--session** *name* — adopt the pane into lot *name*: it leaves
  the current window and is parked hidden in *name* (`@tum-session` = *name*);
  `tum flip <slot>` returns it. With **--others**, every member is parked there.
- **tum complete** *target* **--session** *name* — ensure *name* exists, then
  ensure the target is **visible** beside the host. A missing target is created
  beside the host (not in the lot) — complete never hides.
- **tum close --session** *name* — restrict the close to panes parked in *name*.
- **tum restore** *file* **--session** *name* — name the rebuilt session *name*.

The remaining pane commands — **flip**, **toggle**, **swap**, **pop**,
**position** — **accept** `--session` and ensure the lot exists, but they do
**not** re-scope their pane scan to one session. This is the **scoping
limitation**, and it is deliberate:

A hidden pane lives in its own `@tum-session` lot, which is often a *different*
session from the one you named. `tum flip logs` must find `logs` wherever it is
parked (the default `tum-hidden`, a `tum-toggle-<host>` lot, or a user-named
lot) and bring it back; `tum swap` picks from hidden panes across every lot. If
those commands scanned only the named session, a pane parked in another lot
would be **invisible** to them — flip could not show it, swap could not bring it
in — and the park/unpark mechanism would break. So they scan **every** managed
pane (`list-panes -a`), and `--session` only guarantees the named lot exists
(for example so a following `tum borrow --session X` has somewhere to land).

Concretely: `tum flip logs --session monitoring` ensures `monitoring` exists,
then flips `logs` — which hides `logs` into *its own* `@tum-session` lot (say
`tum-hidden`), or shows it beside the host. The pane does **not** move to
`monitoring` unless `logs` was already borrowed with `--session monitoring`.

The literal `toggle` is rejected everywhere (`--session toggle`) because it
collides with the `tum-toggle-<host>` lot names.

## SEEING SESSIONS

`tum ls` lists every managed pane across all sessions. A **Session** column
appears (right of Pane) only when more than one session is in use — in the
common case there is just `tum-hidden`, so the column is hidden to reduce noise.
To inspect sessions directly, use `tmux list-sessions` and
`tmux list-panes -a -F '#{pane_id} #{@tum-session}'`.

## EXAMPLES

```
tum borrow top --session monitoring   # top created in lot 'monitoring' (hidden); flip brings it to a host
tum adopt db --session monitoring     # adopt 'db' into lot 'monitoring': leaves this window, parked there
tum flip logs --session monitoring    # ensure 'monitoring' exists, then flip 'logs' (in whatever lot logs lives)
tum close --session tum-hidden 'top'  # close 'top' panes parked in the tum-hidden lot only
```

## SEE ALSO

**tum**(1), **tum-borrow**(1), **tum-close**(1),
**tum-toggle**(1), **tum-formats**(5), **tmux**(1)
