# man/

Manpages. Each command and concept has a Markdown source that is rendered to roff at build time.

## Two kinds of file

- **`<name>.<sec>.md`** — the source, in a small Markdown subset (YAML front matter + `## NAME` / `## SYNOPSIS` / `## DESCRIPTION` / `## OPTIONS` / `## EXAMPLES` / `## SEE ALSO`). These are the help framework's source of truth: `tum <cmd> --help` prints the SYNOPSIS and EXAMPLES sections straight from here, and `tum --help` builds the command index from `tum.1.md`. They are installed to `$(DATADIR)/man` so installed `tum` can find them.
- **`<name>.<sec>`** — the rendered roff manpage (no `.md`), produced by `make man` (pandoc, or `scripts/md2man.awk` as a fallback). These are build artifacts (gitignored); installed to `$(MANDIR1)` (section 1) and `$(MANDIR5)` (section 5) for `man tum-close` etc.








## Section 1 (commands)

`tum.1` (the index), and one page per command: `tum-borrow`, `tum-flip`, `tum-toggle`, `tum-position`, `tum-tag`, `tum-break`, `tum-close`, `tum-push`, `tum-pop`, `tum-adopt`, `tum-ls`, `tum-check`, `tum-status`, `tum-save`, `tum-restore`, `tum-select`, `tum-install`, `tum-list`, `tum-remove`, `tum-config`, `tum-bindings`, `tum-complete`, `tum-swap`.

## Audit (DOC-1): page ↔ command/concept ↔ keep/remove

Every shipped man page corresponds to a live command or concept. Removed pages (and the step that removed them):

| Page | Was | Status |
|---|---|---|
| `tum-cleanup.1` | `tum cleanup` | removed (MERGE-1 → `tum check --cleanup`/`--dead`) |
| `tum-save-window.1` | `tum save-window` | removed (MERGE-2 → `tum save --window`) |
| `tum-popup.1`, `tum-command.1`, `tum-prompt.1`, `tum-run.1` | old commands | removed earlier (`tum popup`→gone; `tum command`→`tum run` COMP-1→removed 2026-11-30; `tum prompt` never landed) |

No dangling `SEE ALSO` references to removed pages remain (verified by grep). The kept pages are the 23 command pages above + the 3 concept pages below + `tum.1`.

## Section 5 (concepts)

- **`tum-formats.5`** — the `.util` / `.layout` definition format (fields, env keys, the `{{placeholder}}` input mechanism, args tokenization).
- **`tum-keymap.5`** — the shipped `tum-bindings.conf` keymap and how to remap.








Regenerate after editing a source: `make man` (all) or `make man/tum-close.1` (one). Reinstall with `make install`.
