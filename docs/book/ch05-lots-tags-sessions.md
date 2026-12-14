# Chapter 5 — Lots, tags, sessions (forthcoming)

This chapter is not written yet. The plan below is lifted from
[outline.md](outline.md); when the chapter is written, it replaces this stub.

How to organize the stash once it holds more than a few panes. It covers named stashes created with `--session` (the `monitoring` lot, the `dbg` lot), `tum tag` for re-tagging a pane, and the `tum session` command for lot management. The chapter is honest about the scoping limitation: `borrow`, `adopt`, `close`, and `restore` are fully session-scoped, but `flip`, `toggle`, `swap`, `pop`, and `position` accept `--session` only to ensure the lot exists — they still scan every managed pane across every lot, because a hidden pane lives in its own `@tum-session` lot and scoping the scan to one session would make panes stashed elsewhere invisible to the commands that revive them. The chapter explains why that asymmetry exists and how to live with it.

---

*Everything else in the book is usable today: start at the
[introduction](README.md), or read the [outline](outline.md) for the shape of
the whole tour.*
