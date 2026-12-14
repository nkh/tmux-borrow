# docs/

Design and reference documents for the project (prose, not code).

## Where to start

- **New to tum?** Start with **`design-overview.md`** — the one-page orientation to what tum is and how its commands work. Then `getting-acquainted.md` for the long-form guide. Prefer a book that builds up technique chapter by chapter? **`book/`** is the guided tour (`make book-serve` from the repo root reads it in your browser; chapters 1–3 and 8 are written, the rest are stubs pinned to `book/outline.md`).
- **Changing the code?** Read **`architecture.md`** — the block-level structure and the in-depth maintainer guide.
- **"What exactly does tum do?"** **`requirements.md`** is the canonical spec, written to match the current code exactly.
- **"Why is it designed this way?"** **`design-rationale.md`** carries the reasoning.








## Current documents

- **`requirements.md`** — the canonical spec: every command, the state model, the definitions format, the chooser contract, the keymap, exit policy, global options, config. Matches the code exactly; the document the implementation is measured against.
- **`architecture.md`** — for maintainers. An overview of the large blocks (the two CLIs, tmux as the source of truth, the `@tum-*` protocol, scripts/, man/, t/) and how they interact, followed by an in-depth drill into each block.
- **`design-overview.md`** — the design overview and entry point: what tum is, the host / borrowed-utility / stash mental model, the `@tum-*` state model, a tour of every command grouped by family, the prefix dispatcher, and a walkthrough.
- **`design-rationale.md`** — the *why* behind the design: why pane-scope state, why a hidden session for parked panes, why a LIFO push stack alongside the pool, why owned vs. pool utilities. Includes the lineage from tmuxake and the related-work comparison.
- **`implementation.md`** — how it is built: where the code lives, how the modular layout fits together (`bin/tum` thin dispatcher + `lib/core.sh`, `lib/tree.sh`, `lib/cmd/<cmd>.sh`), the Perl port, and how the test suite is organized.
- **`getting-acquainted.md`** — the long-form user guide: every command, the idea behind each, and the use cases it was built for.
- **`commands-audit.md`** — a walk over every registered command: which overlap (and why they are kept distinct) and which capabilities have no command yet.
- **`dynamic-layouts.md`** — assembling a layout at run time from a script (a `.util` whose `command:` is `bash` and calls `tum borrow` for each member).








## Historical documents (`historical/`)

Earlier design and build documents that are no longer the current state, kept because they carry the reasoning and the journey that produced the current code. Read them to understand *how we got here*, not to learn the current system.

- **`historical/tmux-borrow-requirements.md`** — the original product spec that drove the build. Superseded by `requirements.md`; kept for the prose around each requirement. Where the two disagree, `requirements.md` is authoritative.
- **`historical/implementation-roadmap.md`** — the chronological build plan from empty repo to release (the 0.1 → 0.9.0 evolution of the state store, a test and Make target per step). The build is complete; this is the record of the path.
- **`historical/phase3-roadmap.md`** — the phase-3 build plan (swap, slots fix, `tum run`, exit policy, layout `reuse=`/`command=`, Perl parity). Every item marked done or blocked, with the reason for the blocked ones.








See `historical/README.md` for more.
