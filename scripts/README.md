# scripts/

Support scripts: the chooser, the keymap, manpage rendering, and release tooling. `make install` copies the runtime ones to `$(PREFIX)/lib/tum` and `$(PREFIX)/share/tum`.

## Entries

- **`tum-chooser`** — the reference picker. Contract: `tum-chooser <prompt> <items_file> <output_file>`; reads items one per line, writes the selection to the output file, exit 0 + non-empty = a pick, non-zero / empty = cancelled. Uses fzf when installed **and** stdin is a TTY, otherwise a numbered list that reads the choice from stdin — so the core works with no fzf and from a pipe. Installed to `$(LIBDIR)/tum-chooser`.
- **`tum-bindings.conf`** — the shipped tmux keymap: the `tum-root` / `tum-flip` prefix tables that bind every command to a key (`t b` = borrow, `t x` = close, …). `tum bindings` parses this file. Installed to `$(DATADIR)/tum-bindings.conf`.
- **`tum-completion.bash`** — bash programmable completion for `tum`: subcommands (incl. `tag`); utility/layout names AND file paths after `borrow`/`new`/`adopt` and `-f`/`--profile`; sides then utility names after `position`; utility names as the second arg to `tag`. Source from `~/.bashrc` or the OS completion dir. Installed to `$(DATADIR)/tum-completion.bash`.
- **`md2man.awk`** — the fallback manpage renderer: `man/<name>.<sec>.md` → roff `<name>.<sec>`, used by `make man` when pandoc is not installed.
- **`gen_manpages.py`** — generates the `man/*.md` sources from `bin/tum` doc-comments (the `# cmd_* — …` headers). Run when command synopses change.
- **`install-tmux.sh`** — helper to install a local tmux (for environments without a system tmux ≥ 3.2).
- **`check-release.sh`** — pre-release sanity checks (manpages rendered, tests pass, no leftover TODOs in shipped files).
- **`build_docs_zip.sh`** — packs the docs bundle for distribution.
