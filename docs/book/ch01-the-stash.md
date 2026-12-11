# Chapter 1 — The stash (meet tum)

> **What you'll be able to do after this chapter:** stash a borrowed pane out of your window, get back to a clean editor, and revive that exact same pane — same process, same scroll position, same place — a minute or an hour later. You will also understand the one mental model that every other tum command is built on.

## A busy session

Alex maintains a small Go service called `ledger` that records accounting entries for an internal tool. On a normal afternoon the terminal looks like this: an editor open on `ledger.go` in the left pane, a `tail -f` of the service log on the right, an `htop` tucked in a corner to watch CPU when a batch import runs, and a shell at the bottom for running `go test`. Four panes, all live, all carrying state Alex does not want to lose. The log has scrolled to the exact spot where a stack trace began. The `htop` is sorted by memory. The shell has a half-typed command sitting at the prompt. None of this is precious on its own, but reconstructing it from scratch takes five minutes of muscle memory every time, and five minutes several times a day is an hour a week of pure friction.

The friction is not really about losing the panes. It is about the cycle: you need to focus on one thing, so you close the others to make room; then you need them back, so you reopen them; then you need room again. Each close is a small death — the process is gone, the scroll is gone, the sorted `htop` is gone — and each reopen is a small resurrection that never quite matches the original. tmux gives you splits and popups but no opinion about what to do with the things you are not looking at right now. tum's entire reason to exist is that opinion.

## You do not close utilities, you stash them

Here is the model in one sentence: a utility pane is something you stash when you do not need it and revive when you do, and reviving brings back the exact pane you stashed — same process, same geometry, same place beside your host. The thing that holds stashed panes is called the stash. It is not a folder and not a file; it is a set of hidden tmux sessions that tum keeps around for the sole purpose of stashing panes you are not using right now. When you stash a pane, tum moves it — with tmux's `move-pane`, the process is not restarted — into the stash and records which host it belonged to, which side of the window it lived on, and how big it was. When you revive it, tum moves it back with `join-pane`, restores the side and size, and your editor is exactly where you left it, beside the log that is exactly where it left off.

```
+---- ledger.go ----+-- logs (tail -f) --+
|                   |                     |
|  editor (host)    |  stashed -> back    |
|                   |                     |
+-------------------+---------------------+
         |  htop stashed, htop revived
         v
   [ the stash: hidden sessions ]
```

The diagram is deliberately simple because the idea is. The host pane — here, the editor on `ledger.go` — is where you live. Everything else is a utility you can stash and revive around it. There is no "close the log and reopen it"; there is only "stash the log, revive the log." The process never dies, so the stack trace you were reading is still there when it comes back.

## Meet the stash

Internally, the stash is a few tmux sessions with ordinary names. The default one is called `tum-hidden`, and every time you stash a pane without saying otherwise, that is where it lands. There is also one stash per host that has used `tum toggle` (named `tum-toggle-<host>`), and you can make your own named stashes with `--session`. You do not need to remember any of those names to use tum; in prose we just call all of them "the stash," and the session names only matter when you are scripting or debugging. What matters day to day is that stashed panes are findable: tum scans every managed pane across every stash, so when you ask for `logs` back it does not matter which stash it landed in.

This matters more than it sounds. A common worry with "hidden panes somewhere" is that you will lose track of them — a pane gets stashed, you forget the name, it rots in a hidden session forever. tum avoids that by making the stash searchable by name and by tag. `tum ls` lists every managed pane, shown or stashed, with its name, tag, host, side, size, and which stash it lives in. You will rarely need it, because the commands that revive panes do the finding for you, but it is there the day you want to know what is stashed where.

## A walk through the cycle

Back to Alex. The batch import is about to run and Alex wants the editor full-width to read a long diff. The log, the `htop`, and the shell are all in the way. Without tum, Alex would close two of them and squeeze. With tum, Alex stashes them.

First, the log. Alex has it tagged `logs` (we will see how in chapter 2; for now, tags are just short names). Stashing it is one word:

```
tum flip logs
```

`tum flip` is the toggle: if `logs` is shown it stashes it, if it is stashed it revives it. Alex runs it, and the log pane slides out of the window — its process still running, its scroll position intact, its side (right) and size recorded. The editor expands to fill the space. The window is now just the editor and the shell at the bottom.

```
+---- ledger.go (editor, host) ----+
|                                  |
|                                  |
|                                  |
+----------------------------------+
|  shell                           |
+----------------------------------+
```

Alex stashes the shell the same way and the `htop`, and now the window is one pane: the editor, full-size, on the diff that needed reading. Nothing was killed; three processes are sitting in the stash, waiting. The whole operation took three keystrokes if Alex has `tum flip` bound to a key (chapter 10 covers that), or three short commands if not.

Now the diff is read and Alex wants the log back. Same command, same word:

```
tum flip logs
```

The log pane slides back in on the right, at the exact width it had before, scroll position unchanged, the stack trace still on screen. Alex did not have to remember the side, the size, the file, or the `tail` flags — tum recorded all of it when the pane was stashed and replayed it on revival. That is the whole trick. The log came back as the same object it was, not a freshly started approximation of one.

## Why this is different from "just split again"

It is fair to ask what you gain over splitting a new pane and running `tail -f` again. The answer is state, and state is more than convenience. The `tail` you restart begins at "now" and has lost everything that scrolled before; the `tail` you revive is still where you left it, mid-stack-trace, with the lines that led up to the error still on screen. The `htop` you restart defaults to CPU-sorted; the one you revive is still memory-sorted because you sorted it an hour ago and never told it to stop. The shell you restart is a fresh login with no history; the one you revive still has the half-typed command at the prompt, because stashing does not send input to the process. None of these are heroic saves. They are the small accumulations of context that make a terminal feel like yours instead of a fresh login's, and tum's job is to stop throwing them away every time you need elbow room.

There is a second, quieter gain: you stop dithering. When closing a pane costs its state, you hesitate — "do I really need the room, or am I about to lose something?" — and you end up either squinting at a cramped layout or repeatedly closing and reopening the same tool. When stashing is free, you stash freely. The editor gets full-width for the thirty seconds you need it, the log comes back the moment you do, and no decision has a cost. That is the feel tum is after.

## The host and the utilities

One more piece of the model before we move on: every window has a host. The host is the pane you are actually working in — for Alex, the editor. Utilities attach beside the host, on a side you choose, and the host is where tum commands operate "by default" when you do not name a target. When you stash a utility, the host stays; when you revive one, it comes back beside the host. The host is never stashed and never killed by tum — it is the anchor, and the utilities orbit it. If you have used tmux splits, you have already been doing this informally; tum just names the roles and gives you verbs for moving utilities between "beside the host" and "in the stash."

A window can have more than one utility shown at once — editor on the left, log on the right, shell on the bottom — and you can stash and revive them independently by name or tag. You can also stash the whole set as a group and bring them all back together, which is what layouts (chapter 7) are for. For now, the point is that the host is the center of gravity and every utility is either shown beside it or stashed waiting to be.

## The one mental model

If you take a single idea from this chapter, take this: stashing is reversible by construction. A pane you stash is not gone; it is stashed, with its host, side, and size remembered, findable by name. Every tum command is a flavored version of "move this pane between shown-beside-the-host and stashed" or "create a new pane and decide which of those two states it starts in." `borrow` creates-and-shows (or revives a stashed one). `flip` toggles between shown and stashed. `complete` forces shown. `toggle` is a one-key create-hide-show cycle. `swap` trades a shown pane for a stashed one in the same spot. `push` and `pop` hand a pane across sessions through a LIFO stack. `position` moves a shown pane to a new side. Once you see that they are all moves on the same shown/stashed axis, the command list stops being a list and starts being a vocabulary — and the rest of the book is just learning which word reaches for which move.

## Try it now

Open a tmux session, borrow a utility beside your shell, stash it, and bring it back. You will need at least one utility definition installed; if you ran the shipped `quickstart.sh`, you already have `top` and `logs`. If not, the bare adhoc form needs no definition file at all.

```
tum borrow -- htop          # adhoc: htop beside the current pane, no .util file
tum flip                    # stash it (context-aware: stashes the focused borrowed pane)
tum flip                    # bring it back, same place, same size, same process
```

Run `tum ls` between the two flips and you will see the pane's state flip between `shown` and `hidden` while its pane id stays the same — that id not changing is the proof that no process was restarted. That is the stash, and it is the foundation everything else stands on.
