# tum command audit — overlaps and gaps

This is the result of walking every registered command in `bin/tum` and `bin/tum.pl` (both register the same surface) and asking two questions: which commands overlap enough to confuse a user, and which capabilities have no command at all.

The command surface (27 tokens, including the `clean-up` alias and `help`): borrow, new, run, flip, toggle, position, swap, break, close, cleanup, ls, status, save, save-window, restore, config, command, bindings, cheatsheet, popup, push, pop, adopt, tag, complete, check, help.

## Overlapping commands (and what to do about them)

**`new` is `borrow` with reuse skipped (pool; owned via `--owned`), `run` is `borrow --`.** Both are one-line delegating wrappers kept for back-compat with pre-0.9.0 bindings and muscle memory. They are intentional aliases, each with its own man page. No action — they are documented as aliases in `docs/getting-acquainted.md` and the man pages.

**`command` vs `popup`** overlap in intent (both enumerate the commands and dispatch the picked one) but differ in mechanism: `popup` uses `display-popup` (a float), `command` opens a full-screen window and blocks until q/Esc. They are distinct commands, not aliases — `tum-popup.1` is correct, `docs/design-overview.md` previously called `popup` an alias of `command` (now fixed). They are mutually reachable (each lists the other in its menu), which is a minor UX trap; the guide recommends `popup` for a quick float and `command` for a blocking full-screen menu. No merge — both are useful.

**`cheatsheet` vs `bindings`** both answer "what are the key bindings?" but read different files: `bindings` reads `tum-bindings.tsv` and is an interactive picker (pick a binding → run it); `cheatsheet` reads `tum-bindings.conf` and is a read-only dump. Now that `make bindings` regenerates the `.conf` from the `.tsv`, the two cannot drift. Keep both — `bindings` to act, `cheatsheet` to read.

**`complete` vs `borrow`** are genuinely distinct: `complete` is idempotent ensure-visible (shown → no-op, hidden → show, missing → create; never rearranges shown members); `borrow` resolves (may show/create/rearrange) and accepts `--owned`/`--tag`/`--set`/`-f`/layouts/`--`. Keep both.

**`check` vs `cleanup --orphans`** are the standard inspect/reap pair (read-only orphan list vs re-home). Keep both.

**`ls --status`** was removed (C8): the bulk per-pane glyph view duplicated the State column of `tum ls`. `tum status` (single-pane) and `tum status --bar` (aggregate) cover the glyph views.

**`flip` vs `toggle`** are intentionally separate: `flip` works on the shared stash with multi-slot/name/group targets; `toggle` owns a per-host single slot (`tum-toggle-<host>`). Keep both — the names sound like synonyms but the mechanisms and use cases differ (flip = multi-slot toggle, toggle = one-key drop-down side-pane).

**`swap` vs `flip`** both bring a hidden pane in, but `swap` also *parks the outgoing* (a focused or named shown utility) into the outgoing's place — a true two-way exchange that preserves geometry and side. `flip` only toggles one thing's visibility (no outgoing is parked unless it is the thing being hidden). Keep both — `swap` is for "replace this with that", `flip` is for "show/hide this".

## Missing commands (gaps)

**`restore` for `save`** — was missing, **now added** (`tum restore <file>`, via the V2 `save-window`/`restore` pair). `save` remains export-only for per-pane records; `save-window` + `restore` handle the spatial arrangement.

**`export` for `adopt`** — `tum adopt <name>` already writes a `.util` file (half-export), and `tum save --json` is the bulk runtime export. There is no single verb "print the definition for utility X." Low priority — `adopt <name>` covers the common case (capture a running pane to a `.util`).

**`hide` (idempotent park)** — `complete` is the idempotent *show*; there is no idempotent *hide*. A user who wants "make sure X is hidden" cannot do it with `flip` (flip would show a hidden X). This is a real gap. Recommendation: add `tum hide <name>` as the directional counterpart to `complete`. Not yet implemented; documented as a gap.

**`resize`** — `position` repositions a shown pane; geometry is captured automatically only at hide/push and restored at show/pop. A live resize of a shown pane does not update `geometry`, so it does not persist across a hide/show round-trip. There is no `tum resize <WxH>` to capture the current geometry on demand. Medium priority; documented as a limitation.

**`stack` (list the push stack)** — `push`/`pop` manage a LIFO stack; the stack is only indirectly visible via `ls` (pushed panes show state `pushed`), but the order is not recoverable. Recommendation: add `tum stack` (or `tum ls --pushed`) listing pushed panes by sequence. Low priority.

**`rename`** — `tag` reassigns a slot; `adopt <name>` names at adoption. There is no `tum rename <old> <new>` for a managed utility's name post-creation. Low priority; rarely needed.

## Summary

The intentional aliases (`new`, `run`) and the distinct-but-similar pairs (`command`/`popup`, `cheatsheet`/`bindings`, `complete`/`borrow`, `check`/`cleanup`, `flip`/`toggle`) are all justified and documented. The one closed gap is `restore` (added, via V2). The open gaps are `hide` (the most useful next addition), `resize`, `stack`, `export`, and `rename` — listed here so they are not forgotten.
