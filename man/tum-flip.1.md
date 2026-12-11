---
title: tum-flip
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-flip** — hide or show a borrowed thing by tag or name, or context-aware

## SYNOPSIS

**tum flip** [*match* ...] [**--picker**] [**--group**] [**--session** *name*]

A *match* is a utility name, a layout name, a `namespace:utility` pair, a glob,
or a file path (`./dev.layout`, `/abs/x.util`, `~/x/dev.layout`).

**tum flip** **--pane** *index*|**--pane-id** *%id*

**tum flip** **-h** | **--help**

## DESCRIPTION

Toggle a borrowed thing between shown and hidden.

With a *match* argument, **tum flip** resolves it against **tags** (the pane's
`@tum-slot`) and **utility names**, in this order — the first level with a hit
decides:

1. exact tag
2. exact utility name
3. tag prefix
4. utility prefix

One match flips directly; several open the picker. Tags are globally unique, so
an exact tag match is never ambiguous; a utility name can be shared by several
panes (two `tum borrow --run htop`), so a name match goes to the picker. `tum flip logs`
finds the pane tagged or named `logs`; `tum flip l` finds any pane whose tag or
name starts with `l`.

If the *match* names a **defined** utility or layout (in `~/.config/tum/`) but
no instance exists yet, **tum flip** borrows (creates + shows) it — flip's job
is "show me this", and a missing instance is just "not yet created". The
resolution order above wins on any existing pane, so this only fires when nothing
is instantiated. flip lacks borrow's create-time options (**--position**,
**--tag**, **--set**, **--owned**, **--bg**), so the instance is created with
defaults; use **tum borrow** directly to control creation.

With no *match*, **tum flip** is context-aware:

- If something is shown here (a focused borrowed pane, the host's single shown
  thing, or — when several are shown — a chooser pick), it **hides** it.
- If nothing is shown but a hidden utility is available to this host, it
  **shows** one (chooser if several).
- **--picker** with no *match* lists every flippable pane in the picker instead
  of the context-aware toggle.

Hide parks the pane in the hidden session (clears `host`, captures geometry);
show brings it back beside its host at the recorded size in one `join-pane`
(the size rides the join itself — there is no appear-then-resize flash and no
resize that steals cells from untouched neighbors). A pane
shown on another host's window (hidden, unless it is owned by that host, in
which case the flip is denied) or hidden and reusable by this host is found
wherever it lives. An owned utility flipped back from hidden returns only to
its home pane. Hide and show are hardened against tmux size errors: the hidden
session is kept large with `window-size manual`, so parking a pane never fails
with "pane too small"; a failed move/join is reported and leaves state
consistent.

**Show-side geometry policy.** On revive tum compares the window's current
size with the size recorded at stash time:

- window **unchanged** → **restore**: the pane rejoins at the exact recorded
  width and height, beside its recorded **anchor** (the pane it used to
  split), on its recorded side.
- window **changed** → **follow**: the recorded size would describe an
  arrangement that no longer exists, so the pane takes a fair half-and-half
  share of its anchor's region instead — nothing else in the window is
  resized. (A restore that no longer fits is clamped and says so once, under
  `-v`.)

The default is this automatic rule. The full override ladder, strongest
first:

1. `tum flip --strict` (alias `--restore-geometry`) — forces restore: the
   recorded size is re-imposed, clamped so no pane in the window drops below
   the floor (`@tum-min-pane-size`, default 20x6); siblings resize to make
   room. Use it when you want the old layout back.
2. The utility's own `restore-policy:` field in its `.util` (values
   `restore`|`follow`) — pins that one pane for every show (stamped as
   `@tum-restorepolicy` at create time).
3. The server-wide `@tum-restore-policy` option: `auto` (the default),
   `restore`, or `follow`.
4. Auto — the unchanged-window rule above.

**--interactive** (alias **-i**) shows a hidden utility through the placement
controller instead of committing: a placeholder joins beside the host where
the pane would land and REPLAYS the hidden pane's captured screen content
under the controller banner — you see WHAT you are placing, not just where.
`hjkl`/`HJKL` resize the placeholder, `o`/`i` cycle it to the left/right of
the host, `u`/`d` to the top/bottom; **Enter** places it (focus lands on the
placed pane), **q**/Esc cancels with the window restored bit-identical. Echo
is off for the loop. With several hidden utilities available, a picker narrows
to one first.

A layout's tag toggles **all** its members as a group: a group hide hides
every member; a group show shows every member. A member's own tag toggles just
that member. A bare layout **namespace** (e.g. `dev` over `dev:*`) matches the
whole group — without **--group** it errors with a hint (to avoid accidentally
toggling many panes); with **--group** it flips them all. The process is never
restarted — only moved.

The `Layout` column of **tum-ls**(1) prints `<namespace>:<group-slot>` (e.g.
`dev:5`); that `<group-slot>` is this group's flip handle — `tum flip 5` flips
the whole `dev` group. (A member's own `Slot` is a separate, per-pane tag.)

The picker shows the full `tum ls` row — Utility, Layout, Host, Home, Type,
Slot, Geom, Age, Pane, State — built by the same formatter as `tum ls`, so a
flip item and an `ls` row can never drift apart. tpick is preferred when
interactive; the internal numbered-list fallback runs when tpick is unavailable,
and cancels (exit 1) if stdin is not a tty and has no input (it never blocks a
script). The flip picker is titled `flip: pick a pane` — each tum command owns
its picker title (there is no shared prompt), so a `tag` or `position` picker
never says "flip".

One `tum flip` opens **at most one picker**. With no argument and several panes
shown beside the host, flip opens a single "pick which to hide" picker; if you
cancel it (Esc) flip stops right there — no second picker opens and no pane
changes. (Previously a cancel fell through to a second "pick a hidden utility"
picker; that double-picker is gone.)

Run `tum flip` **inside a borrowed pane** and it hides that utility and leaves
the host window's active pane on the host — the host shell you were sitting in
is never closed or moved. The hidden picker lists every flippable utility,
including one you just hid, so you can flip it straight back; and a pane flipped
back by a real pick returns to the geometry it had before it was hidden.
Cancelling any flip picker (Esc) is a strict no-op: no pane is hidden, restored,
or moved.

## FILE PATHS AND MULTI-PANE LAYOUTS

A *match* may be a **file path** — `tum flip ./dev.layout`,
`tum flip /abs/x.util`, `tum flip ~/x/dev.layout` — which behaves like
`tum borrow <path>` then flips (BUG-2: flip used to refuse paths). A layout name
with or without its suffix is the same: `tum flip dev` equals
`tum flip dev.layout`.

When a *match* is a **multi-pane layout** (several panes share one namespace)
and you have not said "flip them all" with **--group**, flip does **not** error
— it opens the picker listing **every pane belonging to that layout** (as
`ls`-style rows), so you pick the one you mean. `--group` still flips them all
at once.

## flip vs complete

`tum flip` and `tum complete` are close but differ in intent:

- **tum flip** toggles — it hides a shown pane and shows a hidden one. Not
  idempotent (flip twice and you are back where you started). It can hide an
  already-shown pane. Intent: "I want to hide or show this."
- **tum complete** is **ensure-visible** — it shows a hidden pane and creates a
  missing one, but never hides anything. Idempotent (if already shown, nothing
  happens). Intent: "make sure this is visible."

Both borrow a missing target (flip then flips it; complete leaves it shown).

## COMPLETION

`tum flip` + Tab offers only the **flippable names** read from the config dir
(`~/.config/tum/*.util` and `*.layout`) — utility names and layout names. It
offers **no file paths** and **no live state** (no pane ids, no group slots, no
`ns:util` pairs); those are not completed. A prefix narrows the names
(`tum flip sh`<Tab> → `shell`).

## OPTIONS

- **--picker**, **-P**
    Force the picker even when the *match* is unambiguous. `tum flip logs
    --picker` pops up the picker even if only one pane matches `logs`, so you
    confirm the target before flipping. With no *match*, lists every flippable
    pane.
- **--group**
    Flip every pane in a layout namespace match at once. Without it, a bare
    namespace match errors with a hint instead of toggling the whole group.
- **--strict**, **--restore-geometry**
    Force the restore policy on the show side: re-impose the recorded geometry
    even when the window has changed since the stash, clamped so no pane drops
    below `@tum-min-pane-size` (default 20x6). Without it, a changed window
    is followed (the pane takes a fair share of its anchor's region and other
    panes keep their current sizes).
- **-i**, **--interactive**
    Show a hidden utility through the placement controller (see the show-side
    geometry policy above): resize the placeholder with `hjkl`/`HJKL`, cycle
    its side with `o`/`i`/`u`/`d`, place with **Enter** (focus lands on the
    placed pane), cancel with **q**/Esc.
- **--pane** *index*
    Act on the pane at this 0-based index in the current window (the `N:` you
    see in `tmux list-panes`), bypassing the normal slot/name/focus resolution.
    Given before or after the command (`tum --pane 1 flip` or `tum flip --pane 1`).
    The index is window-local and fragile — a hidden (parked) pane leaves the
    window, so use **--pane-id** for a hidden pane. Resolved to an id via
    `list-panes`; out of range exits 2. Only `adopt`, `flip`, `push`, `pop`,
    `break`, `position`, `tag`, and `close` accept it; other commands exit 2.
- **--pane-id** *%id*
    Act on the pane with this exact tmux id (e.g. `%5`) — the stable, session-wide
    id. Same commands and resolution as **--pane**; use it for scripts or hidden
    panes (the id does not change when panes are added, removed, or reordered).
    Given before or after the command (`tum --pane-id %5 flip` or `tum flip
    --pane-id %5`).
- **--popup-size** *WxH*
    Set the popup/picker size for this run (cells `100x40` or percent
    `80%x60%`; default `80%x60%`). Also set globally via
    `tum config popup-size`. See **tum**(1).
- **--session** *name*
    Ensure the named stash exists (created at 200×100 if absent), then
    flip. flip still matches panes in **any** lot — it does not re-scope to one
    session (a hidden pane lives in its own `@tum-session` lot, which may differ
    from *name*); see **tum-session**(7). After: the matched pane hides into its
    recorded lot or shows beside the host, as ever; *name* is guaranteed to exist
    for a following `tum borrow --session *name*`.
- **-h**, **--help**
    Print a short synopsis (the SYNOPSIS and EXAMPLES sections of this page) and exit. For bare **tum**, list every subcommand.

## EXAMPLES

```
tum flip 1               # hide or show the thing tagged '1'
tum flip                 # context-aware: focused pane, or host's single, or chooser
tum flip logs            # flip the pane tagged or named 'logs'
tum flip l --picker      # list every match starting with 'l', pick one
tum flip d --group       # toggle every pane in the 'dev' layout group
tum flip logs --session monitoring   # ensure lot 'monitoring' exists, then flip 'logs'
                                      # (logs hides into its own @tum-session lot, or shows beside the host)
```

## SEE ALSO

**tum-close**(1), **tum-push**(1), **tum-keymap**(5), **tmux**(1)
