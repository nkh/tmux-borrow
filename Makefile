# tmux-borrow — build & test Makefile.
# All tests run against a PRIVATE tmux server socket (`tum-test`), never the
# user's default server. Steps that do not need tmux (pure parsers) never call it.
#
# Quick start:
#   make help          list targets
#   make man           render man/*.md -> man/*.1 / *.5 (pandoc, or scripts/md2man.awk)
#   make test          run every step (PENDING steps print and pass)
#   make test-phase1   run one phase
#   make test-01-defs  run one step

TMUX_BIN          ?= tmux
SOCKET            ?= tum-test
TUM_TEST_SOCKET   := $(SOCKET)
export TUM_TEST_SOCKET

# install destinations (used by `make install`)
PREFIX            ?= /usr/local
BINDIR            ?= $(PREFIX)/bin
LIBDIR            ?= $(PREFIX)/lib/tum
DATADIR           ?= $(PREFIX)/share/tum
MANDIR1           ?= $(PREFIX)/share/man/man1
MANDIR5           ?= $(PREFIX)/share/man/man5

# manpages: man/<name>.<sec>.md  ->  man/<name>.<sec>  (strip the .md)
MAN_MD   := $(filter-out man/README.md,$(wildcard man/*.md))
MAN_ROFF := $(MAN_MD:.md=)

SHELL := /usr/bin/env bash
RUN   := bash t/run.sh

.PHONY: help server server-kill man install check-install clean test test-perl test-both \
        test-phase0 test-phase1 test-phase2 test-phase3 test-phase4 \
        test-phase5 test-phase6 test-phase7 \
        test-00-scaffold \
        test-01-defs test-02-state test-03-tmux \
        test-04-borrow-create test-05-borrow-reuse-host test-06-borrow-pool \
        test-07-new-owned test-08-borrow-noname test-09-input test-10-env \
        test-11-argv test-12-validate \
        test-13-flip-slot test-14-flip-context test-15-close test-16-geometry \
        test-17-push-pop test-18-adopt test-19-ls test-20-check \
        test-21-layout-parse test-22-layout-borrow test-23-layout-anchor test-24-layout-focus \
        test-25-chooser test-26-keymap test-27-status test-28-popup \
        test-29-completion test-30-edge

help:
	@echo "tmux-borrow make targets:"
	@echo "  make server         start the private tmux test server (socket $(SOCKET))"
	@echo "  make server-kill    stop it"
	@echo "  make man            render man/*.md -> man/*.1 / *.5 (pandoc, else scripts/md2man.awk)"
	@echo "  make install        install bin/tum, scripts/, and manpages (PREFIX=$(PREFIX))"
	@echo "  make test           run every step (PENDING steps print and pass)"
	@echo "  make test-phaseN    run a phase (N = 0..7)"
	@echo "  make test-NN-name   run one step (see steps below)"
	@echo ""
	@echo "Steps: 00-scaffold | 01-defs 02-state 03-tmux |"
	@echo "        04-borrow-create 05-borrow-reuse-host 06-borrow-pool 07-new-owned"
	@echo "        08-borrow-noname 09-input 10-env 11-argv 12-validate |"
	@echo "        13-flip-slot 14-flip-context 15-close 16-geometry |"
	@echo "        17-push-pop 18-adopt 19-ls 20-check |"
	@echo "        21-layout-parse 22-layout-borrow 23-layout-anchor 24-layout-focus |"
	@echo "        25-chooser 26-keymap 27-status 28-popup | 29-completion 30-edge"

server:
	@$(TMUX_BIN) -L $(SOCKET) -f /dev/null new-session -d -s __init 2>/dev/null || true
	@echo "test server up on socket $(SOCKET)"

server-kill:
	@-$(TMUX_BIN) -L $(SOCKET) kill-server 2>/dev/null || true
	@echo "test server stopped"

# --- individual steps -------------------------------------------------------
test-00-scaffold:            ; @$(RUN) 00-scaffold
test-01-defs:                ; @$(RUN) 01-defs
test-02-state:               ; @$(RUN) 02-state
test-03-tmux:                ; @$(RUN) 03-tmux
test-04-borrow-create:       ; @$(RUN) 04-borrow-create
test-05-borrow-reuse-host:   ; @$(RUN) 05-borrow-reuse-host
test-06-borrow-pool:         ; @$(RUN) 06-borrow-pool
test-07-new-owned:           ; @$(RUN) 07-new-owned
test-08-borrow-noname:       ; @$(RUN) 08-borrow-noname
test-09-input:               ; @$(RUN) 09-input
test-10-env:                 ; @$(RUN) 10-env
test-11-argv:                ; @$(RUN) 11-argv
test-12-validate:            ; @$(RUN) 12-validate
test-13-flip-slot:           ; @$(RUN) 13-flip-slot
test-14-flip-context:        ; @$(RUN) 14-flip-context
test-15-close:               ; @$(RUN) 15-close
test-16-geometry:            ; @$(RUN) 16-geometry
test-17-push-pop:            ; @$(RUN) 17-push-pop
test-18-adopt:              ; @$(RUN) 18-adopt
test-19-ls:                  ; @$(RUN) 19-ls
test-20-check:               ; @$(RUN) 20-check
test-21-layout-parse:        ; @$(RUN) 21-layout-parse
test-22-layout-borrow:       ; @$(RUN) 22-layout-borrow
test-23-layout-anchor:       ; @$(RUN) 23-layout-anchor
test-24-layout-focus:        ; @$(RUN) 24-layout-focus
test-25-chooser:             ; @$(RUN) 25-chooser
test-26-keymap:              ; @$(RUN) 26-keymap
test-27-status:              ; @$(RUN) 27-status
test-28-popup:               ; @$(RUN) 28-popup
test-29-completion:          ; @$(RUN) 29-completion
test-30-edge:                ; @$(RUN) 30-edge
test-140-geometry-abc:     ; @$(RUN) 140-geometry-abc
test-141-adopt-roundtrip: ; @$(RUN) 141-adopt-roundtrip
test-142-clamp-restore:  ; @$(RUN) 142-clamp-restore
test-143-pop-clamp:      ; @$(RUN) 143-pop-clamp
test-144-interactive:    ; @$(RUN) 144-interactive
test-145-strict-restore: ; @$(RUN) 145-strict-restore
test-146-restore-policy: ; @$(RUN) 146-restore-policy
test-95-pane-option:         ; @$(RUN) 95-pane-option
test-96-adopt-options:       ; @$(RUN) 96-adopt-options
test-97-toggle-parity:       ; @$(RUN) 97-toggle-parity

# --- phases -----------------------------------------------------------------
test-phase0: test-00-scaffold
test-phase1: test-01-defs test-02-state test-03-tmux
test-phase2: test-04-borrow-create test-05-borrow-reuse-host test-06-borrow-pool \
             test-07-new-owned test-08-borrow-noname test-09-input test-10-env \
             test-11-argv test-12-validate
test-phase3: test-13-flip-slot test-14-flip-context test-15-close test-16-geometry
test-phase4: test-17-push-pop test-18-adopt test-19-ls test-20-check
test-phase5: test-21-layout-parse test-22-layout-borrow test-23-layout-anchor test-24-layout-focus
test-phase6: test-25-chooser test-26-keymap test-27-status test-28-popup
test-phase7: test-29-completion test-30-edge

test:
	@for s in $$(ls t/steps/*.sh 2>/dev/null | sed 's#.*/##; s/\.sh$$//'); do $(RUN) $$s; done
	@echo "all steps run (check output above for PENDING/PASS/FAIL)"

# test-perl: run the WHOLE suite against the perl port (bin/tum.pl). bin/tum
# sources t/lib/perl-shim.sh when TUM_IMPL=perl, redirecting every cmd_* to the
# perl CLI; the state helpers stay bash (shared @tum-* protocol). Used to verify
# perl parity — every perl change must keep this 100% green.
test-perl:
	@TUM_IMPL=perl $(MAKE) test

# test-both: bash then perl, fail if either fails. The parity gate.
test-both:
	@$(MAKE) test
	@$(MAKE) test-perl

# catch-all: any step file t/steps/<id>.sh runs via `make test-<id>` without
# being listed explicitly above (used by the feature steps 31..).
test-%: ; @$(RUN) $*

# --- manpages ---------------------------------------------------------------
# man/<name>.<sec>.md -> man/<name>.<sec>. pandoc first; awk fallback otherwise.
man: $(MAN_ROFF)
	@test -z "$(MAN_MD)" && echo "make man: no man/*.md sources yet (step 1.1+ writes them)" || true

# -f markdown-smart keeps -- as two hyphens; without it pandoc's smart
# extension turns --owned into \[en]owned (en-dash) in the rendered roff.
man/%: man/%.md
	@if command -v pandoc >/dev/null 2>&1; then \
	  pandoc -s -t man -f markdown-smart -o $@ $<; \
	elif [ -f scripts/md2man.awk ]; then \
	  awk -f scripts/md2man.awk $< > $@; \
	else echo "make man: need pandoc or scripts/md2man.awk to render $<" >&2; exit 1; fi
	@echo "rendered $@"

# --- install ----------------------------------------------------------------
install: man
	install -D bin/tum $(DESTDIR)$(BINDIR)/tum
	install -D scripts/tum-chooser $(DESTDIR)$(LIBDIR)/tum-chooser
	@# #51: ship the modular library the dispatcher sources (lib/core.sh + one
	@# lib/cmd/<cmd>.sh per command). Without these, an installed bin/tum cannot
	@# source core and every command errors with "cannot source core.sh".
	install -D lib/core.sh $(DESTDIR)$(LIBDIR)/core.sh
	@for f in lib/cmd/*.sh; do [ -f "$$f" ] && install -D "$$f" $(DESTDIR)$(LIBDIR)/cmd/$$(basename $$f); done
	@# #51: ship the picker preview helper (was unshipped -> picker previews broke
	@# on a clean install with no source tree on the lookup path).
	install -D scripts/tum-clip-preview $(DESTDIR)$(DATADIR)/tum-clip-preview
	install -D scripts/tum-bindings.conf $(DESTDIR)$(DATADIR)/tum-bindings.conf
	install -D scripts/tum-bindings.tsv $(DESTDIR)$(DATADIR)/tum-bindings.tsv
	install -D scripts/tum-register-bindings $(DESTDIR)$(BINDIR)/tum-register-bindings
	install -D scripts/tum-completion.bash $(DESTDIR)$(DATADIR)/tum-completion.bash
	@# FEAT-3: ship the example layouts/utils under the data dir so
	@# `tum borrow dev` works on a clean install (no copy to ~/.config/tum).
	@for f in examples/*.layout; do [ -f "$$f" ] && install -D "$$f" $(DESTDIR)$(DATADIR)/layouts/$$(basename $$f); done
	@for f in examples/*.util;    do [ -f "$$f" ] && install -D "$$f" $(DESTDIR)$(DATADIR)/utils/$$(basename $$f);    done
	@for f in man/*.1; do [ -f "$$f" ] && install -D "$$f" $(DESTDIR)$(MANDIR1)/$$(basename $$f); done
	@for f in man/*.5; do [ -f "$$f" ] && install -D "$$f" $(DESTDIR)$(MANDIR5)/$$(basename $$f); done
	@for f in man/*.md; do [ -f "$$f" ] && [ "$$(basename $$f)" != "README.md" ] && install -D "$$f" $(DESTDIR)$(DATADIR)/man/$$(basename $$f); done
	@# create the user config dir + a commented default config (issue: no config
	@# in ~/.config/tum after make install). `tum config --init` writes a commented
	@# template; it refuses to overwrite an existing config. Skipped for staged
	@# installs (DESTDIR set) so package builds don't write into the builder's home.
	@if [ -z "$(DESTDIR)" ]; then \
	  cfg="$${XDG_CONFIG_HOME:-$$HOME/.config}/tum/config"; \
	  if [ ! -f "$$cfg" ]; then \
	    mkdir -p "$$(dirname "$$cfg")" 2>/dev/null; \
	    bin/tum config --init >/dev/null 2>&1 && echo "wrote default config to $$cfg (edit it, or run 'tum config --load')" || echo "skip: could not write $$cfg (run 'tum config --init' later)"; \
	  fi; \
	fi
	@echo "installed tum to $(DESTDIR)$(BINDIR) (manpages to $(DESTDIR)$(MANDIR1) / $(DESTDIR)$(MANDIR5); help sources to $(DESTDIR)$(DATADIR)/man)"

# check-install (#51): assert every runtime file the dispatcher sources or looks
# up is present after `make install`. Run with the same DESTDIR/PREFIX as install:
#   make install DESTDIR=/tmp/stage PREFIX=/usr/local && make check-install DESTDIR=/tmp/stage PREFIX=/usr/local
check-install:
	@err=0; \
	for f in $(DESTDIR)$(BINDIR)/tum $(DESTDIR)$(BINDIR)/tum-register-bindings $(DESTDIR)$(LIBDIR)/core.sh $(DESTDIR)$(LIBDIR)/tum-chooser \
	         $(DESTDIR)$(DATADIR)/tum-clip-preview $(DESTDIR)$(DATADIR)/tum-bindings.conf $(DESTDIR)$(DATADIR)/tum-bindings.tsv $(DESTDIR)$(DATADIR)/tum-completion.bash; do \
	  [ -f "$$f" ] || { echo "check-install: MISSING $$f" >&2; err=1; }; \
	done; \
	miss=0; \
	for f in $(DESTDIR)$(LIBDIR)/cmd/*.sh; do [ -f "$$f" ] || { echo "check-install: MISSING $$f" >&2; miss=1; }; done; \
	[ "$$miss" = 0 ] || err=1; \
	n=$$(ls $(DESTDIR)$(LIBDIR)/cmd/*.sh 2>/dev/null | wc -l); \
	[ "$$n" -ge 23 ] || { echo "check-install: only $$n cmd modules under $(DESTDIR)$(LIBDIR)/cmd/ (need >= 23)" >&2; err=1; }; \
	if [ -z "$(DESTDIR)" ]; then \
	  "$(BINDIR)/tum" -V >/dev/null 2>&1 || { echo "check-install: installed 'tum -V' failed (cannot source core)" >&2; err=1; }; \
	  "$(BINDIR)/tum" --help >/dev/null 2>&1 || { echo "check-install: installed 'tum --help' failed" >&2; err=1; }; \
	fi; \
	[ "$$err" = 0 ] && echo "check-install: OK — every runtime file present ($$n cmd modules)" || exit 1

clean: server-kill
	@rm -rf /tmp/tum-test-* 2>/dev/null || true
	@rm -f man/*.1 man/*.5 2>/dev/null || true

# bindings: regenerate scripts/tum-bindings.conf from the TSV (source of truth).
bindings:
	@scripts/gen-bindings.sh > scripts/tum-bindings.conf
	@echo "regenerated scripts/tum-bindings.conf from tum-bindings.tsv"

# book: build the mdbook (docs/book) to docs/book/book/ with mdbook. The stubs
# (forthcoming chapters) are generated from outline.md first so the sidebar is
# complete. mdbook is fetched to tools/mdbook if not on PATH (make book-mdbook).
MDBOOK := $(shell command -v mdbook 2>/dev/null || echo tools/mdbook/mdbook)

book: book-stubs
	@$(MAKE) --no-print-directory book-mdbook
	@cd docs/book && $(CURDIR)/$(MDBOOK) build
	@echo "book: docs/book/book/index.html"

book-stubs:
	@scripts/gen-book-stubs.sh
	@echo "book stubs: docs/book (forthcoming chapters pinned to outline.md)"

book-check:
	@scripts/gen-book-stubs.sh --check
	@echo "book stubs: in sync with outline.md"

# fetch the mdbook binary (GitHub release) to tools/mdbook/ unless on PATH.
ARCH := $(shell uname -m | sed -e 's/aarch64/aarch64/' -e 's/x86_64/x86_64/')
book-mdbook:
	@if command -v mdbook >/dev/null 2>&1; then echo "mdbook: found on PATH"; \
	else if [ -x tools/mdbook/mdbook ]; then echo "mdbook: tools/mdbook/mdbook"; \
	else echo "mdbook: not found — fetching to tools/mdbook/"; \
	  mkdir -p tools/mdbook; \
	  curl -fsSL "https://github.com/rust-lang/mdBook/releases/download/v0.4.40/mdbook-v0.4.40-$(ARCH)-unknown-linux-gnu.tar.gz" \
	    | tar -xz -C tools/mdbook; \
	fi; fi

# book-serve: live-reload server on http://localhost:3000 (Ctrl-C to stop).
book-serve: book-stubs
	@$(MAKE) --no-print-directory book-mdbook
	@cd docs/book && $(CURDIR)/$(MDBOOK) serve --open

# book-show: one-shot render for a headless box: build, print the URL, and
# keep serving in the background so a remote browser can reach it.
book-show: book-stubs
	@$(MAKE) --no-print-directory book-mdbook
	@cd docs/book && $(CURDIR)/$(MDBOOK) build
	@echo "book-show: serving docs/book at http://0.0.0.0:3000 (background)"
	@cd docs/book && nohup $(CURDIR)/$(MDBOOK) serve -n 0.0.0.0 >/tmp/tum-book-serve.log 2>&1 </dev/null & \
	  sleep 1; curl -fsS --max-time 3 -o /dev/null http://127.0.0.1:3000/ 2>/dev/null && echo "  serving: http://localhost:3000  log: /tmp/tum-book-serve.log" || echo "  (server starting; log: /tmp/tum-book-serve.log)"; \
	  echo "  (kill: pkill -f 'mdbook serve' || fuser -k 3000/tcp)"
