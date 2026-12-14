# Chapter 6 — Saving the moment (forthcoming)

This chapter is not written yet. The plan below is lifted from
[outline.md](outline.md); when the chapter is written, it replaces this stub.

`tum save` snapshots a window or session to a `.util` file, and `tum restore` round-trips it back. The chapter walks the `.util` format in full — `command`, `args`, `cwd`, `slot`, `input` placeholders (like `{{file}}` in `log-tail.util`), `use-process-env`, and environment-variable defaults — so you can hand-write a utility as well as capture one. It covers the create-time prompt (`tum borrow --new log-tail` prompts for a path, fills `{{file}}`, and never re-prompts on re-borrow), the `full-demo.util` example that exercises every field, and the difference between a saved snapshot and a declared layout. The point is that `.util` is the unit of reproducibility for a single pane, and it is the building block the layout DSL composes.

---

*Everything else in the book is usable today: start at the
[introduction](README.md), or read the [outline](outline.md) for the shape of
the whole tour.*
