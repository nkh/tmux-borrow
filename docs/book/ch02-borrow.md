# Chapter 2 — Borrow, the first verb

> **What you'll be able to do after this chapter:** bring `htop`, a log tailer, or any command beside the pane you are working in, on whichever side you want, with one short command. You will understand why the same `tum borrow htop` revives a pane you stashed an hour ago instead of starting a fresh one, and why the size you gave it sticks.

## A pane you did not have to set up

Alex is editing `ledger.go` and wants system stats visible while a batch import runs. The reflex is to split a pane and type `htop`, then resize the new pane down to a reasonable strip, then reposition the cursor in the editor because the split stole focus. Three small actions, repeated every time, none of them the actual goal. tum collapses all three into one verb:

```
tum borrow -- htop
```

`htop` appears beside the editor on the right, sized to a sensible default, and the editor keeps focus. The `--` is the adhoc separator: everything after it is the command to run, and tum creates a managed pane for it with no definition file. If Alex had a `.util` file for htop installed (and the shipped `simple.util` is exactly that — `command: htop`, `slot: 1`), the command would be even shorter:

```
tum borrow simple      # or: tum borrow htop, if you named the file htop.util
```

Either way the result is the same picture. The editor is the host, htop is the utility, and the utility lives on the right because right is the default side.

```
+-- editor (host) --+-- htop --+
|                   |          |
|                   |          |
|                   |          |
+-------------------+----------+
```

The utility is not a plain tmux split. tum has tagged it, recorded which host it belongs to, noted that it lives on the right, and is ready to stash and revive it later by name. The process is started with `split-window` under the hood, but from your side it is just "htop showed up beside my editor." That is borrowing: a utility attached to the host, on a side, ready to be stashed and revived without ever being restarted.

## The side flag

Right is the default, but Alex sometimes wants htop on the left so the editor stays anchored to the right edge of the window, or on top so it spans the full width as a thin strip. The side is a flag, not a re-split. tum briefly stashes the pane and rejoins it with `join-pane` in the orientation that matches the side you named — `join-pane -h` for right, `-h -b` for left, `-v` for bottom, `-v -b` for top — so the process keeps its pid and its state through the move.

```
tum borrow -- htop --position left
```

The four sides, each with the editor as host:

```
LEFT                RIGHT (default)
+-- htop -+-- ed -+  +-- ed -+-- htop -+
|         |       |  |       |         |
+---------+-------+  +-------+---------+

TOP                 BOTTOM
+------ htop ------+  +-- editor ------+
+-- editor -------+   |                |
|                |    +------ htop ----+
+----------------+
```

The flag is spelled `--position` or `--side` (or `-p`), and it also accepts a leading-global form so a key binding can fix the side once for every command: `tum --position left borrow htop` does the same thing. One thing to know: `--side` is for utilities, not layouts. A layout declares each member's side in its file (chapter 7), and telling `borrow` a side for a whole layout would be ambiguous, so tum rejects it with exit 2 rather than guess.

## The sticky-geometry model

Here is the part that makes borrowing feel different from splitting. When you stash a borrowed pane, tum does not just hide it — it records the pane's side, size, and placement on the way out: the pane's own width and height, the size of the window it lived in, its share of that window, and the pane it sat beside (its *anchor*). When you revive it, tum replays that placement in a single `join-pane` that carries the size with it — there is no appear-then-resize flash, and no resize that steals cells from neighbors you never touched.

The size is sticky: it survives the round trip through the stash, so the htop you shrank to a 12-line strip comes back as a 12-line strip, not the default size, and on the side you last had it.

Alex borrows htop on the right at the default size, then resizes it down with tmux's usual `resize-pane` to a thin strip that shows only the top processes. Then Alex stashes it (`tum flip`), reads a long diff full-width, and revives it (`tum flip`). The htop that comes back is the thin strip, on the right, still sorted the way Alex left it. tum captured the geometry on stash and replayed it on revive. Alex never told tum the size; tum noticed.

```
borrow (default)      resize to strip      stash, then revive
+-- ed --+-- htop --+  +-- ed --+-htop-+  +-- ed --+-htop-+
|        |          |  |        |      |  |        |      |
|        |          |  |        |      |  |        |      |
+--------+----------+  +--------+------+  +--------+------+
   (size captured on stash, restored on revive)
```

### Restore or follow: what happens when the window changed

The interesting case is reviving into a window that has changed since the stash — you closed another pane, or you resized something while the utility was away. tum's answer is a two-word policy, applied automatically:

- **restore** — the window is byte-for-byte the size it was at stash time, so the recorded size is meaningful again: the pane rejoins at the exact recorded width and height, beside the pane it used to split (its recorded anchor), on the side you last had it. The placement comes back identical.
- **follow** — the window has changed, so the recorded size describes an arrangement that no longer exists. Forcing it would squash whoever now lives in that space (imagine reviving a 140-column pane into a window that shrank to 80: something would be crushed to nothing). Instead the pane rejoins with a plain half-and-half split of its anchor's region: it takes a fair share of the room that is actually there, and everything else keeps the size you left it.

The default is automatic: restore when the window is unchanged, follow when it changed. Two flags pin the behavior when you want a say:

- `tum flip --strict` (also spelled `--restore-geometry`) forces restore: the recorded size is re-imposed, clamped so no pane drops below the minimum floor (20×6 by default, `@tum-min-pane-size`). Use it when you *want* the old layout back and accept that siblings resize to make room.
- `tum flip --interactive` (the same controller as `tum borrow --interactive`, formerly `--preview`) opens a placement loop instead of committing: a placeholder pane shows where the utility would land — replaying the hidden pane's own screen content under the banner, so you see what you are about to place — `hjkl`/`HJKL` resize it, `o`/`i` cycle it to the left/right of the host, `u`/`d` to the top/bottom, `Enter` places it (and focus lands on the placed pane), `q` or `Esc` cancels with the window restored exactly.

A server-wide default can be pinned with the `@tum-restore-policy` option (`auto`, `restore`, or `follow`; `auto` is the default), and one utility can be pinned for good with a `restore-policy: restore` (or `follow`) line in its `.util` file — a utility that always wants its exact seat back never has to think about it again. When the two disagree, the flag beats the pane, and the pane beats the server.

This is why borrowing is worth a verb. A split you make and resize is ephemeral; the next time you want that layout you remake it. A borrowed pane you resize is durable: the size you chose is now part of the pane's identity, and it follows the pane in and out of the stash. After a few hours of borrowing and stashing, your utilities have learned the shapes you keep giving them, and reviving one feels less like setting up a tool and more like calling it back to its seat.

The stickiness has one consequence worth knowing now. Because size is captured on stash, the size you pass at create time (or the default) is the starting size only; after that, the pane's last-used size is what gets restored. If you want to force a particular size on revive, you can re-borrow with `--new` to start a fresh instance, or use the upcoming `--size` override on the placement cores (chapter 9). For day-to-day use, the sticky default is what you want: the pane is the size you last made it.

## Create versus reuse

Run `tum borrow -- htop` twice in a row, in two different windows, and you might expect two htop panes. You will usually get one. tum's default is to reuse: if a hidden instance of the utility already exists, borrowing revives that one instead of creating a duplicate. The resolution order, when you borrow a named utility with no `--owned` and no `--run`, is three steps:

1. If an instance is already bound to this host, tum re-shows it — the pane you stashed from this very editor comes straight back.
2. Else if a hidden instance of this utility exists anywhere in the stash, tum borrows that one (opening a chooser if several are hidden, so you pick which).
3. Else tum creates a fresh pool instance and borrows it.

This is why `tum borrow htop` after `tum flip htop` does not start a second htop. The first one is sitting in the stash; step 2 finds it and revives it. The process is moved with `join-pane`, not restarted, so the CPU sort you set is still set. Borrowing is, in the common case, "bring back the one I already have," and only falls through to "make me a new one" when there is nothing to bring back.

There are times you do want a fresh pane. Alex might want two htop views — one sorted by CPU, one by memory — side by side. The `--new` flag forces a fresh named instance with no reuse, so a second `tum borrow --new htop` makes a brand-new pane even if one is already hidden:

```
tum borrow --new top       # force a fresh instance, no reuse of a hidden one
```

The opposite choice is ownership. By default a borrowed utility is pool: any host can revive it, which is what makes step 2 above work across windows. With `--owned`, the instance is bound to the current host — its `home` is this pane — and only this host can flip it back in by name. Owned is for the "this is my private scratch htop, no other window should grab it" case. Most of the time pool is right, because pool is what makes the stash feel shared and convenient; reach for `--owned` when a utility genuinely belongs to one editor and you do not want it wandering.

## Naming and tags

A borrowed pane has a name and, optionally, a tag. The name is what `tum flip`, `tum ls`, and `tum close` match against; the tag is a short flip-handle you can hit from a key. For an adhoc borrow the name defaults to the command's basename — `tum borrow -- htop` names the pane `htop` — and you can override it:

```
tum borrow logs --run tail -F /var/log/syslog   # name it 'logs', not 'tail'
tum borrow --name sys -- htop                    # name an adhoc htop 'sys'
```

For a `.util` file the name is the file's basename, and a `slot:` line in the file gives a preferred tag (a hint tum honors only if that tag is free, else it auto-assigns one). You can also pin a tag explicitly with `--tag` (or `--slot`), and tags are globally unique — if another pane already owns the tag you asked for, `tum borrow` errors instead of silently picking a different one. That uniqueness is what makes tags safe to bind to keys: `tum flip 1` always means the one pane tagged `1`, never an ambiguous choice.

The shipped `simple.util` is the smallest example of all of this — `command: htop` and `slot: 1` — and it is worth opening any of the example `.util` files to see the shape: a `command:` line, optional `args:`, `cwd:`, `slot:`, and an `input:` placeholder for create-time prompts (the `log-tail.util` example uses `{{file}}` so you get prompted for a path the first time you borrow it). We will build one from scratch in chapter 6; here the point is just that a utility definition is a few lines and gives you a borrowable, stashable, revivable pane by name.

## Borrowing hidden, into a named stash

Two variants of borrow come up once you start thinking in terms of sessions rather than single windows. `--bg` (also `--hidden` or `--background`) creates the utility already stashed — it does not appear beside the host at all, but it is running and ready to be flipped in later:

```
tum borrow logs --bg            # logs created hidden; tum flip logs brings it in
tum borrow -- htop --bg         # adhoc htop, created hidden
```

`--session NAME` goes further: it creates the utility in a named stash you choose, as a new window in that session, so it lives in `monitoring` (or whatever you name it) rather than the default stash. This is how you keep a set of monitoring tools in their own stash, separate from the adhoc things you stash and revive around an editor:

```
tum borrow top --session monitoring   # top created in the 'monitoring' stash
```

Both forms are idempotent on reuse: if a hidden instance already exists, borrow does not make a second one. And both refuse `--owned` — an owned instance belongs to a host, so it has to live in the host's session, not in a stash. We will come back to named stashes and the honest limits of `--session` scoping in chapter 5; for now, know that `borrow --bg` and `borrow --session` are how you stock a stash ahead of time instead of borrowing-and-stashing in two steps.

## The shape of a borrow

Stepping back, every `tum borrow` is the same shape underneath: decide whether to revive a hidden instance or create a fresh one, decide the host (the focused pane by default), decide the side (right by default), and decide whether the new pane starts shown beside the host or hidden in a stash. The flags are all variations on those four decisions, and once you see the shape, the option list in `tum-borrow`(1) reads as a set of overrides on it rather than a wall of unrelated switches. The manpage is the reference for the exact flag names and exit codes; this chapter is the picture of what they all do together, which is: put a live, named, size-remembering utility beside your host, on the side you want, ready to stash and revive forever after.

## Try it now

Borrow a utility on a side that is not the default, then watch the size stick across a stash. If you have the example utilities installed, `top` and `logs` are ready; otherwise the adhoc form needs nothing.

```
tum borrow -- htop --position left     # htop on the left of the current pane
tmux resize-pane -t <htop-pane> -y 8   # shrink it with ordinary tmux (or your keymap)
tum flip && tum flip                   # stash it, then revive it: still 8 lines tall, still left
```

Between the flips, run `tum ls` and look at the `Geom` column — that is the recorded size that made the revive come back at 8 lines. Then try `tum borrow --new -- htop` to force a second, fresh htop beside the first, and notice that the two are independent: stashing one leaves the other. That is the create/reuse boundary, felt in the hand.
