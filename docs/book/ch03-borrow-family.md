# Chapter 3 — The borrow family, a choreography

> **What you'll be able to do after this chapter:** pick the right move for each situation — stash and revive with `flip`, guarantee something is visible with `complete`, run a one-key side-pane with `toggle`, move a pane across sides with `position`, trade one shown pane for a stashed one in place with `swap`, and hand a pane to another session with `push`/`pop`. You will know which verb to reach for without consulting the manpage.

## One verb made the pane; six move it

Chapter 2 introduced `borrow`, the verb that creates a utility beside your host (or revives one already in the stash). Once a pane exists, everything else you do to it is a move on a single axis: is it shown beside the host, or stashed? The borrow family — `flip`, `complete`, `toggle`, `position`, `swap`, `push`, `pop` — are the distinct moves on that axis, each shaped for a different intent. They look like a list of seven commands; they are really seven ways to say "move this pane between shown and stashed, with a twist." This chapter walks each one as a before-and-after, with the one command that does it, and ends with a guide to which move reaches for which situation.

The reason there are seven instead of one is that intent differs. "Hide this" and "make sure this is visible" sound similar but they are not: the first should hide a shown pane, the second should never hide anything. "Bring a stashed pane back" and "swap what is shown for a stashed pane" sound similar but they are not: the first brings the pane back beside the host wherever there is room, the second brings it back into the exact spot the outgoing pane occupied, stashing the outgoing one first. Each verb in the family is the shortest expression of one of those intents, and using the right one is the difference between a window that behaves the way you expect and one that surprises you.

## flip — the toggle

`tum flip` is the workhorse. It toggles: a shown pane is stashed, a stashed pane is revived, and the same command does both depending on current state. Run `tum flip logs` when `logs` is shown and it stashes `logs`; run it again and `logs` comes back on the right, at the size it had, scroll position intact. With no argument, `tum flip` is context-aware: if a borrowed pane is shown beside the host it stashes that one, and if nothing is shown it revives one (opening a chooser if several are stashed and reusable). The intent it expresses is "I want to hide or show this," and because it is a toggle it is the natural thing to bind to a single key — press once to stash, press again to revive.

Before (`logs` shown beside the editor):

```
+-- ed --+-- logs -+
|        |         |
+--------+---------+
```

After `tum flip logs`:

```
+-- editor (host) --+
|                   |
+-------------------+
   logs -> stash
```

One subtlety: `flip` is not idempotent. Flip twice and you are back where you started, which is the point of a toggle but a trap if you assumed "run flip to make sure it's hidden." For that, you want the next verb.

## complete — the ensure-visible

`tum complete` is `flip`'s cautious sibling. It guarantees a utility is shown: a hidden pane is revived, a missing one is created, and an already-shown one is left alone. It never hides anything. The intent is "make sure this is visible," and it is idempotent — run it ten times and the pane is shown after the first and untouched by the other nine. This is what you want from a binding that must not disturb the layout: a "show me the test runner" key that works whether the runner is stashed, missing, or already on screen, and never accidentally hides it.

Before (`top` is stashed, not shown):

```
+-- editor (host) --+
|                   |
+-------------------+
   top -> [stash]
```

After `tum complete top`:

```
+-- ed --+-- top --+
|        |         |
+--------+---------+
```

The difference from `flip` is the arrow. `flip` could have moved `top` either direction; `complete` only ever moves it one direction — into view. If `top` had already been shown, the before and after pictures would be identical, because `complete` is a no-op on a shown pane. Reach for `flip` when you want a toggle on a key; reach for `complete` when you want a guarantee.

## toggle — the one-key side-pane

`tum toggle` is a single-key cycle for a side pane that lives outside the normal stash. Pressed once with nothing managed for this host, it creates a `bash` side-pane; pressed again, it stashes that pane; pressed again, it revives it. One binding cycles create, hide, show, hide. The pane is stashed in a per-host stash (`tum-toggle-<host>`, one per host that has used toggle) and is deliberately not a `flip` candidate — `tum flip` leaves it alone, so the two commands never fight over the same pane. The intent is "I want a temporary shell beside this pane that goes away when I am done," without writing a definition.

Before (no side pane yet):

```
+-- editor (host) --+
|                   |
+-------------------+
```

After one press of `tum toggle`:

```
+-- editor --+-- bash -+
|            |         |
+------------+---------+
```

After a second press (stashed) and a third (revived), the same `bash` comes back. With an argument it borrows a named utility into the cycle instead of bash (`tum toggle htop`), and with `-- CMD` it runs an adhoc command (`tum toggle -- htop`). The cycle is create, hide, show, hide — so toggle and flip overlap in what they can do to an already-created pane, but toggle's job is the whole create-to-revive cycle on one key, where flip's job is just the hide/show part. Alex binds `toggle` to `Tab` for a scratch shell that appears and disappears without ever being named or stashed into the shared pool.

## position — change the side

`tum position` moves a shown borrowed pane to a different side of the window without restarting it. The pane is briefly stashed, then rejoins the host in the orientation that matches the new side, and the new side and size are recorded so a later `flip` restores the pane there. The intent is "I want this on the other side," and it is the move you reach for when a pane is shown but in the wrong place — you borrowed `logs` on the right and now you want it on the left so the editor hugs the right edge, or you want `htop` on top as a full-width strip instead of a tall right-hand column.

Before (`logs` shown on the right):

```
+-- ed --+-- logs -+
|        |         |
+--------+---------+
```

After `tum position left`:

```
+- logs -+-- ed --+
|        |         |
+--------+---------+
```

The pane is the same pane — same process, same pid — it has just moved across the split axis. `position` resolves its target the same context-aware way `flip` does (the focused borrowed pane, else the host's single shown thing, else a chooser), and if several utilities are shown at once you name the one you mean: `tum position left logs`. Because the new geometry is captured into the pane's state, a subsequent `tum flip` will stash and revive `logs` on the left, not back on the right where it started. `position` is how you teach a pane a new home side.

## swap — exchange in place

`tum swap` trades the shown borrowed pane for a stashed one, and the incoming pane takes the outgoing pane's exact spot — same side, same size. The outgoing is stashed first (its geometry and side captured), then the hidden target is brought back beside the outgoing's parent on the same side and resized to the captured geometry, so the incoming pane lands where the outgoing was. This is unlike `flip`, which only hides or shows beside the host and does not preserve the outgoing pane's place. The intent is "replace what is shown here with a stashed pane, without losing the spot," and it is the move for the swap-to-shell pattern: a utility pane that cannot accept input is swapped out for a shell, the input runs in the shell that takes its place, and the utility is swapped back — all without losing position or size.

Before (`logs` shown on the right; `db` is stashed):

```
+-- ed --+-- logs -+    db -> [stash]
|        |         |
+--------+---------+
```

After `tum swap db`:

```
+-- ed --+-- db ---+    logs -> [stash]
|        |         |
+--------+---------+
```

The `db` pane is in the exact rectangle `logs` occupied — same width, same height, right side. `swap` takes zero, one, or two arguments: with none it stashes the focused utility and picks the incoming from every stashed pane; with one (`tum swap db`) it stashes the focused and brings that named pane in; with two (`tum swap beta alpha`) it stashes the shown `beta` and brings the stashed `alpha`, and the outgoing need not be focused. If the swap fails after the outgoing has been stashed, tum rolls back — the outgoing comes back to its place and the incoming is stashed again, so the pre-swap state is restored. Reach for `swap` when the spot matters; reach for `flip` when it does not.

## push and pop — cross-session handoff

`tum push` detaches the focused borrowed pane onto a LIFO stack — the pane is stashed with no host, its geometry recorded and a push sequence stamped on its state. `tum pop` attaches the top of that stack to the current host, at the geometry recorded when it was pushed, and consumes the pane from the stack (its push field cleared, host set to the new pane). Push here, pop there: a utility travels from one session to another without a layout file, without a name lookup, and without ever being restarted. A pushed pane is deliberately not reachable by `tum flip` — it has no host — so you bring it back only with `pop`, which keeps the push stack separate from the normal stash.

Before (session A has the editor with `logs` beside it; session B is just a shell):

```
session A:                session B:
+-- ed --+-- logs -+      +-- shell (host) --+
|        |         |      |                  |
+--------+---------+      +------------------+
```

After `tum push` in session A (`logs` leaves for the stack):

```
session A:                session B:
+-- editor (host) --+     +-- shell (host) --+
|                   |     |                  |
+-------------------+     +------------------+
   logs -> [push stack]
```

After `tum pop` in session B (`logs` arrives beside the shell):

```
session A:                session B:
+-- editor (host) --+     +-- sh --+-- logs -+
|                   |     |        |         |
+-------------------+     +--------+---------+
                          logs <- [push stack]
```

The intent is cross-session handoff. Alex keeps a `ledger` REPL live in a dev session and sometimes needs it in the session attached to the staging box; `push` here and `pop` there moves the exact REPL — open query, prompt history, the lot — without re-establishing the connection. `pop` is LIFO (last pushed, first popped), and if the stack is empty it does nothing. Both `push` and `pop` accept `--pane` and `--pane-id` to act on an explicit pane instead of the focused one, which is what a script wants when the focused pane is not the target.

## When to reach for which

The family is small enough that the hard part is not memorizing flags but choosing the verb. The decision comes down to what you want to happen to the spot and what you want to happen to the pane you are not looking at. Here is the map, in the order you will reach for them:

- **flip vs complete** — reach for `flip` when you want a toggle (one key that hides and shows), reach for `complete` when you want a guarantee ("this is visible, no matter what state it was in"). `flip` can hide a shown pane; `complete` never hides. If a binding must not accidentally dismiss a pane, it is `complete`, not `flip`.
- **flip vs toggle** — reach for `flip` for panes that live in the shared stash and have names/tags, reach for `toggle` for an unnamed, per-host side pane you cycle on one key. `toggle`'s pane is not a `flip` candidate, so the two never collide; if you toggled a pane into existence, toggle it back, do not flip it.
- **swap vs flip** — reach for `swap` when the spot must be preserved (the incoming pane takes the outgoing's exact side and size), reach for `flip` when the spot does not matter (the pane just shows beside the host or stashes). `swap` is for in-place exchange; `flip` is for show/hide.
- **position vs the rest** — reach for `position` when a pane is shown but on the wrong side. It does not stash or swap; it relocates a shown pane across the split axis and records the new home. None of the other verbs change a pane's side; `position` is the only one that does.
- **push/pop vs flip** — reach for `push`/`pop` when the pane needs to travel to a different session, reach for `flip` when it stays in the same window. A pushed pane is invisible to `flip` until it is popped, so the push stack is a clean channel between sessions that the local stash does not entangle.

The unifying idea, one more time: every one of these is a move on the shown/stashed axis, flavored by what should happen to the spot and to the other pane. `flip` moves either direction. `complete` moves only into view. `toggle` moves a per-host pane through a create-hide-show cycle. `position` moves a shown pane across sides. `swap` moves a stashed pane into a shown pane's spot and the shown pane into the stash. `push` moves a shown pane onto a cross-session stack; `pop` moves the stack top back into view. Seven intents, seven verbs, one axis.

## Try it now

Run each move once on a borrowed pane and watch the before-and-after match the diagrams. Start with one utility and feel the difference between a toggle and a guarantee.

```
tum borrow -- htop              # show htop beside the host
tum flip                        # stash it (context-aware: focused borrowed pane)
tum complete htop               # guarantee it is visible — revives the stashed one
tum position left               # now move it to the left side, same process
```

For `swap` and `push`/`pop` you need a second pane to trade or hand off. Borrow a second utility, stash it, then swap it into the first one's spot:

```
tum borrow -- top --bg          # create 'top' already stashed
tum swap top                    # stash the focused htop, bring 'top' into its exact spot
```

Finally, if you have a second tmux session open, push a pane there and pop it back: run `tum push` in one session, switch to the other, and run `tum pop`. The pane arrives at the size and side it had when it left, and `tum ls` in the first session no longer lists it — it has a new host now. That is the whole family, felt in the hand.
