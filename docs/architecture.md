# tum — Architecture

> **Audience: maintainers.** This document describes the structure of the tum codebase at the block level, then drills into each block for someone changing the code. It is the companion to `docs/requirements.md` (the *what*) and `docs/implementation.md` (the shorter *how it's built* overview). For the design *why*, see `docs/design-rationale.md`; for the build history, see `docs/historical/`.

The codebase is two interchangeable CLIs (`bin/tum` in Bash, `bin/tum.pl` in Perl) that orchestrate tmux. All dynamic state lives in tmux pane-scope user options named `@tum-*`; the tmux server is the sole source of truth. Supporting scripts (chooser, keymap, completion, a save/restore engine, manpage + bindings generators) live in `scripts/`; the man pages in `man/`; the test suite in `t/`.

---

# Part I — Overview

## The large blocks

```
                         ┌─────────────────────────────────────────────┐
                         │                   tmux server                │
                         │  (panes, windows, sessions; @tum-* options)  │
                         │              — the source of truth —         │
                         └─────────────────────────────────────────────┘
                            ▲                                ▲
            _tm wrapper ────┘                                │
            (TUM_SOCKET /                                    │
             TUM_TMUX)                                       │  @tum-* protocol
                                                         ┌───┴──────────────────┐
                                                         │                      │
   user / keymap ──▶  bin/tum  (Bash, thin dispatcher)  ◀── parity ──▶  bin/tum.pl  (Perl)
   (#(tum …))         │  resolve lib dir (lib/ or $PREFIX/lib/tum)        └─ parse_global_opts
                      │  source lib/core.sh + lib/tree.sh + lib/cmd/*.sh
                      ▼
   lib/   ◀── sourced ──   core.sh (helpers + tum() dispatcher + registry),
                           tree.sh (V2 save/restore engine — native, #51),
                           cmd/<cmd>.sh (one file per command: cmd_borrow, …)
                          │
                          ▼
   scripts/  ◀── invoked by contract ──   tum-chooser (fzf), tum-clip-preview
   (external)                              (picker preview), gen-bindings.sh,
                                           gen-completion.sh, md2man.awk, …

   man/      ◀── generated from ──   man/*.md  (rendered by gen_manpages.py /
                                          md2man.awk; short help extracted
                                          from the same source)

   t/        ◀── exercises both CLIs ──  124 step scripts + harness + assert +
                                          perl-shim (TUM_IMPL=perl redirects
                                          every cmd_* to bin/tum.pl)
```

## How the blocks interact

1. **Entry.** A user types `tum <cmd> …`, presses a keymap binding (every binding shells out to the same `tum` commands), or a tmux status-bar interpolation runs `#(tum status …)`. The Bash CLI `bin/tum` (or the Perl CLI `bin/tum.pl`, a feature-for-feature port) parses leading global options, resolves the command by shortest-unique-prefix, and hands the rest to the command function.

2. **State.** Every command reads and writes state through one wrapper group (`_tm` / `tum-state` in Bash; `tmux` / `state_*` in Perl). State is **not** serialized in a file or database — it is a set of tmux pane-scope user options (`@tum-<field>`), one per field. Because the options travel with the pane across `move-pane`/`join-pane`, hide/show is just moving the pane between the host window and a stash session; the binding follows automatically.

3. **The stash.** Hiding a utility `move-pane`s it into a dedicated session (`tum-hidden` by default, or a per-host `tum-toggle-<host>` lot for `tum toggle`). Showing it `join-pane`s it back. The process never restarts; its scrollback, cwd, and state survive. Empty stash sessions are closed so the lot stays tidy.

4. **External helpers, invoked by contract.** When a command must choose among several candidates it calls the chooser (`@tum-chooser`, default `tum-chooser` on PATH; falls back to `@tum-picker`/`tpick`; then to an internal numbered-list read from stdin). `tum save --window`/`restore` use the **native** tree engine (`lib/tree.sh` in Bash, the `_tree_*` subs in `bin/tum.pl`) — no Python in the runtime path (#51 removed the former `scripts/tum-tree.py`). The keymap and completion are generated from `tum-bindings.tsv` (the source of truth) by `scripts/gen-bindings.sh` and `scripts/gen-completion.sh`.

5. **Verification.** `make test` runs 124 step scripts (1569 assertions) against `bin/tum` on a private tmux socket. `make test-perl` runs the *same* 124 steps against `bin/tum.pl` via `t/lib/perl-shim.sh` (which redirects every `cmd_*` to the Perl CLI while keeping the state/tmux helpers in Bash, so both CLIs are exercised against the shared `@tum-*` protocol). `make test-both` is the parity gate: both must be green.








## The five concerns, separated

| Concern | Where it lives | Notes |
| --- | --- | --- |
| Command logic | `bin/tum` `cmd_*` (Bash), `bin/tum.pl` `cmd_*` (Perl) | The only thing that differs between the two CLIs. |
| tmux access | `_tm` group (Bash), `tmux()` (Perl) | Honors `TUM_SOCKET`/`TUM_TMUX`; the rest of the code never calls `tmux` directly. |
| State | `tum-state` group (Bash), `state_*` (Perl) | Pane-scope `@tum-<field>` options; `_TUM_STATE_FIELDS` is the single source of truth for the field list. |
| External UI / generators | `scripts/` | Chooser, keymap, completion, save/restore engine, manpage + bindings generators. |
| Tests | `t/` | 124 steps; harness + assert + perl-shim; private socket `tum-test`. |

---

# Part II — In-depth (for maintainers)

## 1. `bin/tum` — the Bash CLI

A single sourceable script. Sourcing it (`source bin/tum`) defines every `cmd_*` function and helper so the test suite (and a user's shell) can call them directly; running it (`tum <cmd>`) goes through `main`/the dispatcher. The file is organized as a stack of helper groups, then the command functions, then the dispatcher at the bottom.

### 1.1 The dispatcher (`cmdtrie`)

A small name-only trie (lines ~191+). Every registered command name is inserted; `cmd_resolve <prefix>` returns the unique match, or lists candidates (exit 2 = ambiguous, and the caller opens a picker). Global options (`--position`, `--dry-run`, `--color[=mode]`, `--picker`, `--no-popup`, `--popup-size`, `-v`/`--verbose`, `--json`, `--session`) are consumed only in leading position; the remaining argv is handed to the command handler, which parses its own options. `--dry-run` prints every tmux command to stderr without executing (read subcommands still run, so logic stays sound).

The `cmd_*` registry is also the source for `tum complete` (auto-generated completion, so it can never drift) and for the `tum`/`tum help` command index.

### 1.2 The `_tm` wrapper group

Every tmux interaction goes through `_tm` and its helpers (`_tm_split`/`_tm_join`/`_tm_move`/`_tm_kill`/`_tm_list`/`_tm_popup`). It honors `TUM_SOCKET` (→ `tmux -L <socket> -f /dev/null`) and `TUM_TMUX` (the binary path), so the test suite points it at a private server. tmux version quirks, quoting, and pane-id verification live here; **the rest of the code never calls `tmux` directly** — this is the seam that lets the perl port swap in its own `tmux()` wrapper without touching command logic.

`--dry-run` is implemented inside `_tm`: mutating subcommands are skipped (the command is printed to stderr), read subcommands still run.

### 1.3 The `tum-state` group — the store

All state read/write goes through one group: `tum_state_set`/`tum_state_get`/`tum_state_wipe`/`tum_state_of`. State is a set of pane-scope tmux user options, one `@tum-<field>` per field. `tum_state_get` returns a three-way status — `set`, `unset` (live pane, field empty), or `error` (dead pane / broken socket) — so a single probe distinguishes a hidden pane from a dead one.

`_TUM_STATE_FIELDS` is the single source of truth for the field list and drives `state_wipe`, the tab-delimited bulk scan format (`_TUM_SCAN_FMT`), and the reconstructed `tum:util=..;host=..;…` display string. A field rename cannot silently desync them.

### 1.4 The bulk scanner

`tum ls`, `tum check`, `tum flip`, `tum resolve`, `tum push`/`tum pop`, `tum swap`, `tum tag` all read every field for every pane in **one** `tmux list-panes -a -F` pass, using a tab-delimited format built from `_TUM_STATE_FIELDS`. This is the performance invariant: a `close` or `save` over dozens of panes is a handful of tmux calls, not hundreds. `_tum_scan_record` parses one line into the `_TUM_REC` associative array.

### 1.5 The stash + geometry

`tum_park`/`tum_unpark` move a pane between the host window and the stash session (`tum-hidden` by default; `TUM_HIDDEN_SESSION` overrides). `tum toggle` uses a per-host lot (`tum-toggle-<host>`) so its side-pane is isolated from the shared pool. Geometry is captured at hide/push (`tum_geom_capture`) and restored at show/pop (`tum_geom_restore`); `@tum-start` is stamped at creation and read per-pane by `tum ls` to compute the Age column.

### 1.6 The chooser / picker

Three tiers, in order: `@tum-chooser` (an external script that reads `key<TAB>display` items on stdin and writes the selected whole line(s) to stdout; `scripts/tum-chooser` is the fzf reference); `@tum-picker`/`tpick` (a popup picker, auto-defaulted to the `tpick` binary on PATH); and an internal numbered-list fallback read from stdin. `@tum-popup` floats the chooser in a `display-popup`. Items may carry a display label after a tab (`pane\tlabel`); the picker returns field 1 (the pane id). Configured-but-not-found is an error; unconfigured-and-not-found is the fallback.

PICK-2: every picker that acts on a pane builds its label with the ONE shared `ls`-row formatter (`_tum_ls_row_from_rec` in bash, `ls_row` in perl) that `cmd_ls` also calls, then aligns the columns (`_tum_picker_rows` / `_picker_rows`, space-joined like the `ls` table) keeping the pane id as the clean key. So a picker item shows the full `tum ls` row (Utility/Layout/Host/Home/Type/Slot/ Geom/Age/Pane/State) and can never drift from `ls`; the perl close picker no longer drops the layout namespace.

### 1.7 Definitions parser

`tum_defs_path` resolves a name to a `.util`/`.layout` file on the load path (`$XDG_CONFIG_HOME/tum/`, `~/.config/tum/`, `~/.tum/`, then the bundled `examples/`). Definitions are flat `key:value`, parsed by one `while IFS=: read` loop (no sections, no hierarchy). Special keys: `command`, `args`, `cwd`, `slot`, `input`, `use-process-env`, `layout_id`, `focus`, `exit`. Every non-special line is an environment variable. Layout members are top-level lines, not a `members:` wrapper. `input:` lines carry `<name> [default=<v>] [choices=<a,b>]`; at create time `tum_prompt_inputs` shells out to `tprompt` (hard dep, >= 0.8.4) with positional `(!)name|prompt|default|values` specs (a field without `default=` gets tprompt's required marker `!`, so tprompt itself fails naming the input) and substitutes `{{name}}` into command/args/cwd per-token. Interactive (tty) runs prompt on the terminal; scripted runs tee stdin into a temp answers file and pass `--answers-from` (tprompt no longer reads answers from stdin). tprompt always runs with `--error-message`, and a prompting failure is relayed to stderr unconditionally (never via the `-v`-gated error helper) — an unanswered input is an interactive-request failure, so both the terminal user and a calling script see the reason and exit code 1.

### 1.8 Save / restore

`tum save` exports per-pane records as layout-format fragments (or JSON with `--json`). `tum save --window`/`tum restore` handle the spatial arrangement with the **native** tree engine (`lib/tree.sh` in Bash, the `_tree_*` subs in `bin/tum.pl`; #51 removed the former Python `scripts/tum-tree.py`), the V2 nested-tree reconstruction. A tmux pane layout is a guillotine partition, so the final rectangles can be re-bisected recursively (find a full-length cut at a pane edge that separates the panes into two non-empty groups; split there; recurse). The algorithm is proven by `scripts/nested-tree-v2-fuzz.py`.

### 1.9 Config, bindings, completion, help

- **`tum config`** — the schema view (KEY/VALUE/DEFAULT/STATUS) plus config-file persistence: `--load` re-reads `$XDG_CONFIG_HOME/tum/config`, `--init` writes a commented default, set writes back to the file. The schema marks which keys are honored vs. no-op.
- **Bindings** — `scripts/tum-bindings.tsv` is the source of truth; `scripts/gen-bindings.sh` regenerates `scripts/tum-bindings.conf` from it (`make bindings`). `tum bindings` lists every binding to stdout (read-only); `--popup` wraps it in a read-only display-popup. The `.conf` header says "do not edit by hand."
- **Completion** — `scripts/gen-completion.sh` generates `scripts/tum-completion.bash` from the dispatcher's registry; `tum complete` is the runtime ensure-visible command (different thing, despite the name).
- **Help / manpages** — every `tum <cmd>` takes `-h`/`--help`. The short help is extracted from the manpage markdown (`man/tum-<cmd>.1.md`) so help and manpage cannot drift. `make man` renders `man/*.md` to `man/*.1`/`*.5` (pandoc, or `scripts/md2man.awk` as a fallback).








## 2. `bin/tum.pl` — the Perl port

A feature-for-feature port. It parses its own argv (`parse_global_opts` + per-command option loops), dispatches through `cmd_resolve` (same cmdtrie semantics), and shells out to tmux via its own `tmux()` wrapper. State goes through `state_set`/`state_get`/`state_wipe`/`scan_managed` against the **same** `@tum-*` options, so a pane created by the Bash CLI is correctly read by the Perl CLI and vice versa. The result-emission helper `_result()` is tty-aware (silent at a tty, prints when piped; `-v` forces print; `--json` prints `{"pane":"<id>"}`), matching the Bash `_tum_result`. Action-command confirmations (`closed N pane(s)`, `cleaned up N pane(s)`, `tum config: @tum-…=…`, `saved window …`, `adopted N pane(s) …`) go through a parallel helper — `_say` (Perl) / `_tum_say` (Bash) — that prints only when narration is on (`-v`/`--verbose` or `@tum-verbose` read live); on a terminal without `-v` the action is silent, matching the error-policy helper `_tum_err`.

### 2.1 Parity verification (`t/lib/perl-shim.sh`)

When `TUM_IMPL=perl`, sourcing `bin/tum` also sources the shim, which overrides every `cmd_*` to shell out to `perl bin/tum.pl <cmd>`. The state/tmux helpers (`_tm`, `tum_state_*`, the test harness's `tum_t`) stay Bash — they are thin wrappers over the shared `@tum-*` protocol, so they read exactly what Perl wrote. `make test-perl` runs the whole 99-step suite this way; `make test-both` runs Bash then Perl and fails if either fails. **Every Perl change must keep this green.**

## 3. `scripts/` — external helpers and generators

| File | Role |
| --- | --- |
| `tum-chooser` | The reference fzf chooser (invoked by the chooser contract). |
| `tum-bindings.tsv` | The keymap source of truth (table, group, key, desc, command). |
| `tum-bindings.conf` | The sourced keymap, generated from the `.tsv` by `gen-bindings.sh`. |
| `gen-bindings.sh` | `.tsv` → `.conf` generator (`make bindings`). |
| `gen-completion.sh` | dispatcher registry → `tum-completion.bash`. |
| `tum-completion.bash` | bash completion (generated; do not edit by hand). |
| `lib/tree.sh` / `_tree_*` (perl) | The V2 nested-tree save/restore engine, native to each port (`save --window`/`restore`); #51 replaced the former `tum-tree.py`. |
| `tum-clip-preview` | ANSI-aware fzf preview clip helper (Perl; used by both ports' pickers). |
| `nested-tree-v2-fuzz.py` | The fuzzer that proves the reconstruction algorithm. |
| `gen_manpages.py` / `md2man.awk` | `man/*.md` → `man/*.1`/`*.5` (pandoc preferred, awk fallback). |
| `install-tmux.sh` | Extracts a bundled tmux + libevent for the sandbox/CI. |
| `check-release.sh`, `build_docs_zip.sh` | Release packaging helpers. |

## 4. `man/` — manpage sources

28 markdown sources: `tum.1.md` (overview + index), one `tum-<cmd>.1.md` per subcommand, `tum-formats.5.md` (the `.util`/`.layout` format), `tum-keymap.5.md` (the keymap), `tum-bindings.1.md`. Generated `.1`/`.5` are gitignored; the markdown is canonical. Short help is extracted from the same source.

## 5. `t/` — the test suite

- **`t/steps/<NN-name>.sh`** — 124 step scripts. Each sources `t/lib/assert.sh` + `t/lib/harness.sh` + `bin/tum`, calls `plan()`, asserts, and the EXIT trap reports pass/fail.
- **`t/lib/harness.sh`** — private tmux server management (`tum_server_start`, socket `tum-test`), `tum_t` (every test tmux call), and shared state helpers.
- **`t/lib/assert.sh`** — `assert_eq`/`assert_match`/`assert_contains` + the `plan`/report machinery.
- **`t/lib/perl-shim.sh`** — the `TUM_IMPL=perl` redirect (see §2.1).
- **`t/run.sh`** — dispatches `t/run.sh <id>`; a missing script prints `PENDING` and exits 0, so `make test` is green from day one.








**Test environment note.** tmux is run via the `scripts/tmux` wrapper (it sets `LD_LIBRARY_PATH` to the bundled `.tmux-lib` and execs `.tmux-pkg/usr/bin/tmux`), and `tprompt` (for the input-prompting steps) must be on PATH. Put `scripts/` and the tprompt directory on PATH, or the input steps (09/11/87) skip/fail.

## 6. The `@tum-*` protocol — the contract between the two CLIs

This is the invariant that lets Bash and Perl interoperate and that the test suite holds stable.

**Per-pane state fields** (`_TUM_STATE_FIELDS`, each in its own `@tum-<field>` pane-scope option):

| Field | Meaning |
| --- | --- |
| `util` | utility name (from the `.util` file, or `adhoc`/`adopted-*`) |
| `host` | host pane id (empty when hidden/pooled) |
| `home` | home host for owned utilities (empty for pool) |
| `slot` | flip-flop slot key (a digit or letter) |
| `geometry` | saved geometry, restored on show |
| `src` | origin: `defined`, `adhoc`, `adopted-*`, … |
| `layout` | layout group + slot (`gid:gs`) |
| `session` | stash session name |
| `push` | push/pop stack sequence |
| `position` | side (`right`/`left`/`top`/`bottom`) the pane was shown on |
| `exit` | exit policy (`close`/`keep`/`keep:failed`/`shell`/`shell:<cmd>`) |

`@tum-start` (creation time, for `tum ls` Age) is stamped at create and read per-pane by `ls`; it is not in the bulk-scan format.

**Global `@tum-*` config options** (read by the runtime; see `tum config` for the schema with defaults + honored/no-op status): `@tum-chooser`, `@tum-picker`, `@tum-host-glyph`, `@tum-borrowed-glyph`, `@tum-hidden-session`, `@tum-popup`, `@tum-popup-size`, `@tum-color`, `@tum-common-commands`, `@tum-exit` (default exit policy). (`default-position` is a `tum config` key only — set via `tum config default-position <side>`, but not yet read by the runtime; see **tum-config**(1).)

**Visibility is derived, not stored.** A pane whose `host` is set is shown; a pane whose `host` is empty is hidden. `@tum-managed 1` marks a stash session window.

## 7. Key invariants and gotchas

- **One tmux call for the bulk scan.** Never add a per-pane `show-options` loop to a scanner; extend `_TUM_SCAN_FMT` (derived from `_TUM_STATE_FIELDS`) instead.
- **State on the pane, never the title.** Curses apps overwrite the title; the `@tum-*` options are safe. Do not be tempted to mirror state to the title for debugging — it will be lost.
- **Both CLIs must stay green.** `make test-both` is the gate. A change to command logic in `bin/tum` almost always needs the parallel change in `bin/tum.pl`; the shim will catch the drift.
- **`scripts/tum-bindings.tsv` is the source of truth** for the keymap; the `.conf` is generated. Edit the `.tsv`, run `make bindings`.
- **Completion is generated from the registry.** Adding a command adds it to completion automatically; do not hand-edit `tum-completion.bash`.
- **Short help comes from the manpage markdown.** Changing a synopsis in one place changes both `tum <cmd> --help` and the manpage.
- **`save --window` is V2-only.** There is no flat v1; the nested-tree reconstruction is the algorithm. If it fails on a layout, the fuzzer (`nested-tree-v2-fuzz.py`) is the tool to reproduce it.
- **`tprompt` is a hard dependency for `input:` declarations.** Without it on PATH, a utility with `input:` lines errors at create time (no silent fallback to empty values).
