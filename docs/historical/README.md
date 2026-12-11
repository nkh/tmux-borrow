# docs/historical/

Earlier design and build documents that are no longer the current state of the project, but are kept here because they carry the reasoning and the journey that produced the current code. Read them to understand *how we got here*, not to learn the current system — for that, start at `docs/README.md`.

## What lives here

- **`tmux-borrow-requirements.md`** — the original product spec that drove the build. It states the *what* the implementation was measured against at design time. Superseded as the canonical spec by `docs/requirements.md`, which is regenerated to match the current code exactly. Kept because it is the document every earlier design decision refers back to, and because the prose around each requirement (the *why this requirement exists*) is not reproduced verbatim in the current spec. Where the two disagree, `docs/requirements.md` is authoritative.

- **`implementation-roadmap.md`** — the chronological build plan from empty repo to release, with a test and a Make target for every step. The build it describes is complete; the roadmap is a record of the path, including the 0.1 → 0.9.0 evolution of the state store (a single serialized `@tum-state` string split into per-field pane-scope options). Not a plan for future work.

- **`phase3-roadmap.md`** — the phase-3 build plan: swap, slots fix, `tum run`, exit policy, layout `reuse=`/`command=`, short-options sweep, bindings popup, Perl parity. Every item is marked **done** or **blocked**; the blocked items (save-window v2 nested tree, `tpane`) are recorded here with the reason. A snapshot of the decisions locked at the start of phase 3.








## Cross-references

The current docs (`design-overview.md`, `design-rationale.md`, `implementation.md`) originally pointed at `docs/tmux-borrow-requirements.md` as "the spec." Those pointers now resolve to `docs/requirements.md`; the original spec is here.
