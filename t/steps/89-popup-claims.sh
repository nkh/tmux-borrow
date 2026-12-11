#!/usr/bin/env bash
# t/steps/89-popup-claims.sh — 0.10.0: every man "display-popup" / popup claim
# has a matching code call (doc-reality parity).
#
# This is the observability test for the bindings/bindings/command doc-reality
# drift: the man pages promised a popup but the code printed to stdout (bindings),
# hand-rolled a terminal list (bindings), or silently did nothing (command). It
# greps the code + man pages so the suite can no longer stay green while the docs
# and code disagree.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
plan "89 — popup claims match code (doc-reality parity)"
ROOT="$(cd "$HERE/.." && pwd)"

# --- A. bindings: man says "print to stdout"; code must NOT pop ------------
cheat_src="$(sed -n '/^cmd_bindings()/,/^}/p' "$ROOT/bin/tum" "$ROOT/lib/core.sh" $ROOT/lib/cmd/*.sh)"
assert_not_contains "$cheat_src" '_tum_ls_popup' "A1: bindings prints to stdout (no _tum_ls_popup pipe)"
lsp_src="$(sed -n '/^_tum_ls_popup()/,/^}/p' "$ROOT/bin/tum" "$ROOT/lib/core.sh" $ROOT/lib/cmd/*.sh)"
assert_contains "$lsp_src" 'display-popup' "A2: _tum_ls_popup uses display-popup"
assert_contains "$lsp_src" '_tum_popup_size' "A3: _tum_ls_popup reads _tum_popup_size (sized popup)"

# --- B. bindings: stdout list (+ --popup read-only reminder); never runs ------
bind_src="$(sed -n '/^cmd_bindings()/,/^}/p' "$ROOT/bin/tum" "$ROOT/lib/core.sh" $ROOT/lib/cmd/*.sh)"
assert_not_contains "$bind_src" 'tum_picker' "B1: bindings is read-only (no tum_picker, never runs a pick)"
assert_not_contains "$bind_src" 'pick [1-' "B2: bindings no longer hand-rolls a numbered list"
assert_contains "$bind_src" 'tum-bindings.conf' "B3: bindings reads tum-bindings.conf (same source as bindings)"

# --- D. popup-size: _tum_popup_size defaults to 80%x60% (FEAT-2: percent default) --
ps_src="$(sed -n '/^_tum_popup_size()/,/^}/p' "$ROOT/bin/tum" "$ROOT/lib/core.sh" $ROOT/lib/cmd/*.sh)"
assert_contains "$ps_src" '80%x60%' "D1: _tum_popup_size has the 80%x60% default"

# --- E. man pages: no stale "window-based command launcher" claim ------------
assert_not_contains "$(cat "$ROOT/man/tum.1.md")" 'window-based command launcher' "E1: man tum.1 has no stale window-based command claim"

# --- F. perl parity: tum.pl matches the new contracts -----------------------
# Since the perl split, cmd_<x> lives in lib/perl/cmd/<x>.pl and shared helpers
# (_layout_existing) in lib/perl/core.pl; search them all (fall back to a
# monolithic bin/tum.pl for older checkouts).
PERL_SRC="$ROOT/bin/tum.pl $ROOT/lib/perl/core.pl $ROOT/lib/perl/cmd/*.pl"
assert_not_contains "$(sed -n '/sub cmd_bindings/,/^}/p' $PERL_SRC)" 'pick [1-' "F2: perl cmd_bindings no longer hand-rolls"
assert_contains "$(sed -n '/sub _layout_existing/,/^}/p' $PERL_SRC)" 'shown' "F3: perl has _layout_existing (idempotent borrow)"
assert_contains "$(sed -n '/sub cmd_ls/,/^}/p' $PERL_SRC)" 'no managed panes' "F4: perl cmd_ls still references the nothing-managed line (verbose-gated)"

exit 0
