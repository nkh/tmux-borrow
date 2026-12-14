# Chapter 4 — Adopt and break, taming wild panes (forthcoming)

This chapter is not written yet. The plan below is lifted from
[outline.md](outline.md); when the chapter is written, it replaces this stub.

`tum adopt` takes an existing tmux pane — one you started by hand, or one a script dropped into your window — and makes it a managed utility: anonymous (no file, borrowable and closeable like any utility) or named (command, args, cwd, and environment captured from `/proc/$pid/` into a `.util` file you can edit). `tum break` is the inverse: it promotes a borrowed side pane into its own standalone tmux window with `break-pane`, wiping its tum state so it stops being managed. The scenario is a layout you built by hand that you now want reproducible — adopt the panes you want to keep, break the one that outgrew its side-pane role. The chapter covers `--others` for adopting a whole window as a group, `--hide` to stash an adopted pane on adoption, and `-o`/`--output` to write a captured `.util` to a specific path.

---

*Everything else in the book is usable today: start at the
[introduction](README.md), or read the [outline](outline.md) for the shape of
the whole tour.*
