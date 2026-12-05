# Implementation

This document describes how tmux-borrow is built: where the code lives, how it talks to tmux, how state is stored, and how the chooser and keymap plug in. It is the companion to `requirements.md` (the canonical spec) and `architecture.md` (the block-level structure + in-depth maintainer guide). For the build history see `historical/`; for usage, see the manpages in `man/`.

## Modular layout: core + per-command modules

The Bash runtime is split across a thin dispatcher and a library directory (#51). `bin/tum` resolves the library directory (the source tree's `lib/` when running from the checkout, `$PREFIX/lib/tum` when installed), sources `lib/core.sh`, `lib/tree.sh`, and every `lib/cmd/<cmd>.sh`, then dispatches `tum <cmd> …` to `cmd_<cmd>`. The split is mechanical — function bodies are byte-for-byte identical to the former monolithic `bin/tum` — so a caller can still `source bin/tum` and exercise any `cmd_*` function directly (the test suite and the `TUM_IMPL=perl` parity shim rely on this).

- `lib/core.sh` — the shared core: the `tum-tmux` and `tum-state` function groups, the definition parser, the popup/chooser helpers, the command registry (`_TUM_CMDS`), the global-option parser, and the `tum()` dispatcher itself.
- `lib/cmd/<cmd>.sh` — one file per command (`borrow`, `flip`, `save`, …), each defining `cmd_<cmd>`. Sourced after core.
- `lib/tree.sh` — the V2 nested-tree reconstruction + replay engine used by `tum save --window`/`tum restore` (native Bash; #51 replaced the former Python `scripts/tum-tree.py`).
- `bin/tum` — the thin dispatcher: bash version check, `_TUM_ROOT`/`TUM_VERSION`, module-path resolution, `source` core + tree + every command module, then `tum "$@"` when executed directly (and the `TUM_IMPL=perl` shim hook when sourced by the test harness).

A feature-for-feature Perl port lives at `bin/tum.pl` and speaks the same `@tum-*` protocol, so a pane created by one CLI is read correctly by the other; `make test-both` runs the whole suite against both and fails if either fails (see `architecture.md` §2.1 for the parity shim). The tree engine is native to each port — `lib/tree.sh` (Bash) and the `_tree_*` subs in `bin/tum.pl` (Perl) — so no Python runs in the runtime path. The supporting code outside the two CLIs:

- `scripts/tum-chooser` — the reference fzf chooser, invoked by contract.
- `scripts/tum-clip-preview` — the ANSI-aware fzf preview clip helper (Perl; used by both ports' picker preview templates).
- `scripts/tum-bindings.tsv` — the keymap source of truth; `tum-bindings.conf` is generated from it by `scripts/gen-bindings.sh` (`make bindings`).
- `scripts/tum-completion.bash` — bash completion, generated from the dispatcher's registry by `scripts/gen-completion.sh`.
- `scripts/gen_manpages.py` / `scripts/md2man.awk` — render `man/*.md` to `man/*.1`/`*.5` (pandoc preferred, awk fallback).
- `scripts/parity-check.py` — the bash↔perl flag-set parity gate (test-time; not runtime).








The runtime is Bash + Perl only — no Python in the runtime path. `make install` ships `lib/core.sh`, `lib/cmd/*.sh`, `lib/tree.sh`, `scripts/tum-clip-preview`, and the data files; `make check-install` asserts every sourced/looked-up file is present (so `tum save --window`, `tum restore`, and picker previews work on a clean install with no source tree on the lookup path).

## The `tum-tmux` function group

Every tmux interaction goes through one `tum-tmux` function group (the `_tm` wrapper and its helpers `_tm_split`/`_tm_join`/`_tm_move`/`_tm_kill`/ `_tm_list`/`_tm_popup`). It honors `TUM_SOCKET`/`TUM_TMUX` so the test suite can point it at a private server (`tmux -L tum-test -f /dev/null`). tmux version quirks, quoting, and pane-id verification live in this one group; the rest of the code never calls `tmux` directly.

## The `tum-state` function group

All state read/write goes through one `tum-state` function group. State is kept as a set of pane-scope tmux user options, one `@tum-<field>` per field — there is no serialized `@tum-state` string (an earlier design used one; 0.9.0 split it into per-field options so the bulk scanners read every field in one tab-delimited `list-panes` pass with no per-field round-trip and no `;`-string re-parse). The pane title is never used to store state.

The eleven fields, each in its own `@tum-<field>` option (`@tum-start`, the creation time used for `tum ls` Age, is stamped at create and read per-pane by `ls`; it is not in the bulk-scan format):

| Field | Meaning |
| --- | --- |
| `util` | The utility name (from the `.util` definition, or `adhoc` for `adopt`). |
| `host` | The host pane id this utility is bound to (empty when hidden/pooled). |
| `home` | The home host for owned utilities (`tum borrow --owned`/`--new`); empty for pool utilities. |
| `slot` | The flip-flop slot key (a digit or letter). |
| `geometry` | The saved geometry, restored on show. |
| `src`  | Where the utility came from: `defined`, `adhoc`, `adopted-*`, etc. |
| `layout` | The layout group and slot this pane is a member of (`gid:gs`). |
| `session` | The stash session (the hidden session, or a per-host toggle lot). |
| `push` | The push/pop stack sequence (for hand-off between sessions). |
| `position` | The side (`right`/`left`/`top`/`bottom`) the pane was shown on. |
| `exit` | The exit policy (`close`/`keep`/`keep:failed`/`shell`/`shell:<cmd>`). |

The accessors:

- `tum_state_set <pane> <field> <value>` — write one `@tum-<field>` option (`set-option -p`).
- `tum_state_get <pane> <field>` — read one field (`show-options -p -v`); returns a three-way status: `set`, `unset` (live pane, field empty), or `error` (dead pane / broken socket), so a single probe distinguishes a hidden pane from a dead one.
- `tum_state_wipe <pane>` — unset every `@tum-<field>` option on the pane (it is no longer managed).
- `tum_state_of <pane>` — a reconstructed `tum:util=..;host=..;…` display string derived from the per-field options (display/compatibility only; not the store).
- `_TUM_STATE_FIELDS` is the single source of truth for the field list, driving `state_wipe`, the tab-delimited scan format, and the reconstructed string.








Because programs cannot overwrite tmux user options, a curses app that re-asserts the pane title cannot lose state. The batch scanners (`tum ls`, `tum check`, `tum flip`, `tum resolve`, `tum push`/`tum pop`) read every field for every pane in one `tmux list-panes -a -F` pass using a tab-delimited format built from `_TUM_STATE_FIELDS`.

## The chooser contract

The chooser is an external script that reads `key<TAB>display` items on stdin and writes the selected whole line(s) to stdout. `tum` finds it via the `@tum-chooser` tmux option (default `tum-chooser` on `PATH`); when that is unset it falls back to `tpick` (`@tum-picker`, default `tpick`). The reference implementation is `scripts/tum-chooser` (fzf); any script that honors the contract works. Commands that need a chooser fall back to a numbered list read from stdin when no chooser is available. `@tum-popup` (env `TUM_POPUP`) floats the chooser in a tmux popup via `display-popup`.

## The keymap

The key bindings ship as a single static file, `scripts/tum-bindings.conf`, that you source from `tmux.conf` and edit in place to remap. Every binding shells out to the same `tum` commands scripts use, so the keymap and the CLI cannot drift.

## Help and manpages

Every `tum <cmd>` takes `-h`/`--help`, and every command has a manpage. The manpage sources live in `man/*.md` and are rendered to `man/*.1` / `man/*.5` by `make man` (pandoc, or `scripts/md2man.awk` as a fallback). Short help is extracted from the manpage markdown so the two never disagree.

## What tmux still owns

tmux remains responsible for panes, windows, sessions, splitting, sizing, focus, and terminal presentation. tmux-borrow only orchestrates: it moves panes between the host and the hidden session, tracks the binding in `@tum-*` options, and offers a chooser and keymap on top. The `@tum-*` options travel with the pane across `move-pane`/`join-pane`, including across sessions.
