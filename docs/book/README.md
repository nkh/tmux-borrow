# tum — a guided tour

tum is a layer over tmux that lets you borrow utilities beside whatever pane you are working in, stash them out of the way when you do not need them, and bring them back unchanged a minute or an hour later — without ever closing the process. This book is how you learn what that is good for. The manpages (`tum-borrow`(1), `tum-flip`(1), and friends) tell you what each flag does; this book tells you what you can do with all of them together, which is the only thing that makes a feature-dense tool actually get used.

## Who this is for

You already use tmux, you already lose your place when you close a pane to make room, and you have already re-typed `tail -f` more times than you want to admit. You do not need to be sold on the terminal; you need to be shown, concretely, that you can keep four live tools around an editor and still have a clean place to think. If you have never opened a manpage for tum, this is the right place to start; if you have read them all and still cannot picture how the commands compose, this is also the right place. The book assumes you are comfortable with tmux basics (panes, windows, sessions) and nothing else.

## How to read it

Read it a chapter at a time, in order. The book is cumulative: chapter 3 assumes you read chapter 2, chapter 8 assumes you read 1 through 3. Each chapter is a self-contained 15 to 30 minute read that opens with a short "What you'll be able to do" box and closes with a "Try it now" box of two or three real commands you can run the moment you finish reading. Every concept arrives as a concrete scenario first and the flags second — flags are the punchline, never the opening line. A thin story about a developer named Alex maintaining a small Go service called `ledger` carries the technique through the early chapters without burying it; once the moves are second nature the story fades and the patterns stand on their own.

## A note on the figures

Every layout in this book is drawn as an ASCII diagram, not a screenshot. tmux is a visual tool and real stills would carry the point further, but the screenshot harness that would produce them — a script that drives a tmux session from a `.layout` file and captures deterministic, diffable PNGs — is planned and not yet built. ASCII diagrams have one virtue that matters here: they cannot drift from the commands that produce them, because they are the commands. When the harness exists, the figures will be regenerated from the same `.layout` files the book already quotes, and nothing in the prose will change.

## Table of contents

| Chapter | Title | One-line description |
| --- | --- | --- |
| 1 | [The stash (meet tum)](ch01-the-stash.md) | The mental model: you do not close utilities, you stash them. |
| 2 | [Borrow, the first verb](ch02-borrow.md) | `tum borrow`: bring htop or a log tailer beside your editor, on any side. |
| 3 | [The borrow family, a choreography](ch03-borrow-family.md) | `pop`, `swap`, `flip`, `toggle`, `complete`, `position` as distinct moves. |
| 4 | Adopt and break, taming wild panes | `tum adopt` takes a live pane into the stash; `tum break` promotes a side pane to its own window. |
| 5 | Lots, tags, sessions | Organizing the stash: named lots, `tum tag`, `tum session`, and the honest scoping limit. |
| 6 | Saving the moment | `tum save` and the `.util` format: snapshot a window and round-trip it with `tum restore`. |
| 7 | Dynamic layouts, your tmux as code | The `.layout` DSL: declarative, reproducible, shareable, version-controllable environments. |
| 8 | [The gallery](ch08-gallery.md) | A visual pattern catalog of real layouts you can borrow today. |
| 9 | Scripting tum | tum as a library: host targeting, pane ids, structured output, and what a script can and cannot yet express. |
| 10 | Keymaps and ergonomics | `tum keymap`, `bindings.conf`, making tum vanish into muscle memory. |
| 11 | MCP: an AI that arranges your panes | A Model Context Protocol surface an AI agent reads to assemble layouts for you. |
| 12 | Cheat sheet and reference map | A dense one-pager plus a goal-to-command-to-chapter index back to the manpages. |

Chapters 1, 2, 3, and 8 are written and linked above. The rest are forthcoming; the [outline](outline.md) sketches what each will cover so you can see the shape of the whole book now. The mdbook sidebar shows all twelve chapters plus the appendices; the unwritten ones render as short stubs pinned to the outline, so the full shape is browsable, not just promised.

## Reading it as a book

This directory is a real [mdbook](https://rust-lang.github.io/mdBook/). From the repo root:

```
make book          # one-shot HTML build -> docs/book/book/index.html
make book-serve    # live-reload dev server at http://localhost:3000
make book-show     # headless box: build + background server on 0.0.0.0:3000
make book-check    # CI: fail if the stubs drifted from outline.md
```

`make book` fetches the `mdbook` binary to `tools/mdbook/` on first use if it is not on PATH. The generated stubs for forthcoming chapters come from `scripts/gen-book-stubs.sh` — never hand-edit them; edit [outline.md](outline.md) (or write the chapter, replacing its stub).

