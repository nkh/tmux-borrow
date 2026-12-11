#!/usr/bin/env bash
# scripts/check-release.sh — Phase 7.3 release review.
# Verifies the docs/install/help contract: make man renders every manpage;
# make install places bin/tum, the scripts, and the manpages into a DESTDIR;
# tum --help lists every command; every tum <cmd> --help prints a SYNOPSIS;
# the tum-borrow manpage rendered. Not a numbered test step (the roadmap leaves
# 7.3 as a review), but a repeatable check.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE" || exit 1
fail=0
ok()   { printf 'PASS  %s\n' "$1"; }
bad()  { printf 'FAIL  %s\n' "$1" >&2; fail=1; }

# 1. make man renders every manpage
make man >/dev/null 2>&1
n1="$(ls man/*.1 man/*.5 2>/dev/null | wc -l)"
[[ "$n1" -ge 15 ]] && ok "make man rendered $n1 manpages" || bad "make man: only $n1 manpages"

# 2. make install to a DESTDIR (does not touch the live system)
dest="$(mktemp -d)"
if make install DESTDIR="$dest" PREFIX=/usr/local >/dev/null 2>&1; then ok "make install DESTDIR succeeds"; else bad "make install DESTDIR failed"; fi
[[ -x "$dest/usr/local/bin/tum" ]]                              && ok "install: bin/tum placed + executable" || bad "install: bin/tum missing"
[[ -f "$dest/usr/local/lib/tum/tum-chooser" ]]                  && ok "install: tum-chooser placed"          || bad "install: tum-chooser missing"
[[ -f "$dest/usr/local/share/tum/tum-bindings.conf" ]]          && ok "install: tum-bindings.conf placed"    || bad "install: bindings missing"
[[ -f "$dest/usr/local/share/tum/tum-completion.bash" ]]        && ok "install: completion placed"           || bad "install: completion missing"
ls "$dest"/usr/local/share/man/man1/tum*.1 >/dev/null 2>&1      && ok "install: man1 pages placed"           || bad "install: man1 missing"
ls "$dest"/usr/local/share/man/man5/tum*.5 >/dev/null 2>&1      && ok "install: man5 pages placed"           || bad "install: man5 missing"
rm -rf "$dest"

# 3. tum --help lists every command
out="$(bin/tum --help)"
for c in borrow flip close push pop adopt ls check status; do
  [[ "$out" == *"$c"* ]] && ok "tum --help lists $c" || bad "tum --help missing $c"
done

# 4. every tum <cmd> --help prints a SYNOPSIS
for c in borrow flip close push pop adopt ls check status; do
  o="$(bin/tum "$c" --help 2>&1)"
  [[ "$o" == *"SYNOPSIS"* ]] && ok "tum $c --help prints SYNOPSIS" || bad "tum $c --help: no SYNOPSIS"
done

# 5. a representative manpage rendered (non-empty roff)
[[ -s man/tum-borrow.1 ]] && ok "man/tum-borrow.1 rendered (non-empty)" || bad "man/tum-borrow.1 missing/empty"
[[ -s man/tum-formats.5 ]]   && ok "man/tum-formats.5 rendered (non-empty)"   || bad "man/tum-formats.5 missing/empty"

if [[ $fail -eq 0 ]]; then printf '\n-- release review passed --\n'; exit 0
else printf '\n-- release review FAILED --\n' >&2; exit 1; fi