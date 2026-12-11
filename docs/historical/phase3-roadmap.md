# tum — phase 3 implementation roadmap

The build plan for phase 3, with every decision locked and each item marked **done**, **pending**, or **blocked**. Decisions are restated in plain English so this file stands on its own. Items 2, 3, 5, 8, 11 (partial) shipped in the first phase-3 commit; items 4, 6, 7, 9, 11 (full), 12, 14 in the second.

## Locked decisions (all nine)

1. **Short-option collision** — `--position` is `-p`, `--picker` is `-P` (capital). Mnemonic: position / Picker. The two can appear on one command.
2. **Layout attrs** — `reuse=yes` (reuse a hidden instance instead of a duplicate) and `command=<cmd>` (a member that is a raw command, not a .util file).
3. **User-named parking sessions** (`--session`) — persist when empty; `cleanup --dead` still reaps dead panes inside them.
4. **`--lookup-host-process`** — opt-in only via the flag; never automatic.
5. **swap-to-shell fallback** — a dedicated hidden "prompt-shell" utility is the swap target, not any hidden shell.
6. **`_tum_pick`** — internal to tum; tprompt keeps its own picker.
7. **`tpane`** — rename of `pane-picker`. **Blocked**: no `pane-picker` tool exists in the tree (see item 13).
8. **Auto-gen completion** — the completion command list is generated from the dispatcher's registry, so it can never drift.
9. **save-window** — **blocked on a nested-tree v2**; no flat v1 ships.
10. **Slots** — implement the fix (exact membership + global scan), no migrate.








## Status at a glance

| # | Item | Status |
| --- | --- | --- |
| 1 | tprompt | done (separate project) |
| 2 | swap | done |
| 3 | slots fix | done |
| 4 | flip/toggle separation + toggle `-n`/`-P` | done |
| 5 | tum run | done |
| 6 | ls dynamic columns + width + `--popup` | done |
| 7 | exit policy (`@tum-exit`) | done |
| 8 | auto-gen completion | done |
| 9 | layout `reuse=`/`command=` attrs | done |
| 10 | save-window | **blocked** (v2 nested tree) |
| 11 | short-options sweep | done |
| 12 | bindings popup | done |
| 13 | tpane | **out of scope** (the pane-picker tool lives in another project; not tum's to rename) |
| 14 | Perl parity | **done** — `bin/tum.pl` is at parity with `bin/tum` (exit policy, layout reuse=/command=, full cmd_cleanup, flip/toggle/push/pop/import/position/break, input/env/argv, ls color, status glyphs, save JSON, bindings, V2 save-window/restore). `make test-both` runs the whole suite against both (1178+/0). |

## What shipped

**First commit** — slots fix (3), swap (2), tum run (5), auto-gen completion (8), short-option collision fix (11-partial).

**Second commit** — layout `reuse=`/`command=` attrs (9), flip/toggle separation
+ toggle `-n`/`-P` (4), ls dynamic columns + terminal-width truncation + `--popup`
(6), exit policy `close`/`keep`/`keep:failed`/`shell`/`shell:<cmd>` with `@tum-exit` (7), full short-options sweep `-p`/`-P`/`-n`/`-u`/`-f`/`-s`/`-t`/`-d`/`-j` (11), bindings popup from a TSV source of truth + `<prefix> B` (12), Perl `cmd_swap` parity (14). Each has a test step, manpage (where a new command exists), and a completion entry. Full suite: 83 steps, 1166 passed, 0 failed.

## Blocked / pending

- **save-window (10)** — waits on the nested-tree reconstruction from absolute pane coordinates (the v2 you locked). No flat v1.
- **tpane (13)** — the decision is "rename pane-picker," but no `pane-picker` tool exists in the tree. Confirm what it refers to (external tool, planned tool, or `scripts/tum-chooser`) before this can proceed.
- **Perl parity (14)** — **done.** `bin/tum.pl` now ports the `exit:` policy (`@tum-exit`, `remain-on-exit`, `shell:` wrapping), the layout `reuse=`/`command=` attrs, the full `cmd_cleanup` (with `keep:failed` differentiation), flip/toggle/ push/pop/import/position/break, the input/env/argv subsystem, ls color, status glyphs from `@tum-*` options, save JSON, the bindings/cheatsheet/config commands, and the V2 `save-window`/`restore` (via `scripts/tum-tree.py`). The pre-existing "borrow after flip tracks the wrong host" gap is fixed (the reuse path was rewritten; verified by a borrow→flip→borrow round-trip in both bash and perl). `t/lib/perl-shim.sh` + `make test-perl`/`test-both` run the whole suite against the perl port.
- **Full TSV→conf generation (12)** — **done.** `scripts/gen-bindings.sh` + `make bindings` regenerate `tum-bindings.conf` from `tum-bindings.tsv` (the source of truth). The `.conf` header says so; do not edit the `.conf` by hand.
- **`keep:failed` cleanup (7)** — **done.** `tum cleanup --dead` differentiates: `keep` is never reaped (persists on purpose), `keep:failed` is reaped only on a clean exit (`#{pane_dead_status} == 0`), so a failed run is preserved for inspection and a successful one is cleaned up. Both bash and perl.
