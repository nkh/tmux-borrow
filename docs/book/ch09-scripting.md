# Chapter 9 — Scripting tum (forthcoming)

This chapter is not written yet. The plan below is lifted from
[outline.md](outline.md); when the chapter is written, it replaces this stub.

tum as a library for shell scripts and CI: host targeting with `--to <pane-id>` so a script does not depend on which pane happens to be focused, `--pane-id`/`--pane`/`--from`/`--from-tag`/`--from-lot` for selecting source and destination, and `--session` for scoping. It covers the feedback flags that make tum pipe-friendly — `--print-pane-id`, `--print-tag`, `--json`, `--quiet` — and the `tum query` read primitive with `--tsv` and `--json` output for stable, scriptable columns. The chapter is honest about the granularity gap and links into the scripting-granularity analysis: what a script can express today (host, side, size, session, lifecycle, determinism via `--exact`, machine-readable output) and what it still cannot. The pipe examples show borrowing a pane, capturing its id, and resizing or labeling it from outside tum in one pipeline.

---

*Everything else in the book is usable today: start at the
[introduction](README.md), or read the [outline](outline.md) for the shape of
the whole tour.*
