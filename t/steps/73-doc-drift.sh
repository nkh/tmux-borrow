#!/usr/bin/env bash
# t/steps/73-doc-drift.sh — Step (doc-drift sweep, Part 2): docs must match the
# code. Locks three fixed drifts: the stash session is `tum-hidden` (not
# the `tum-default` the man pages claimed), the `tum ls` column header in the
# man page is `Geom` (matching the code, not `Geometry`), and the perl port
# prints the same version string as bash (no `-perl` dev suffix leak).
#
# Run:  make test-73-doc-drift   (pure text; does not need tmux)
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"

plan "73 — doc-vs-code drift invariants"

ROOT="$(cd "$HERE/.." && pwd)"

# The stash session is tum-hidden (bin/tum default). No user-facing doc
# should call it tum-default.
bad="$(grep -rlE 'tum-default' "$ROOT"/man/*.md "$ROOT"/docs/*.md "$ROOT"/README.md 2>/dev/null)"
if [[ -z "$bad" ]]; then
  ok "no 'tum-default' parking-session name in docs/man"
else
  fail "docs still say 'tum-default': $bad"
fi

# man/tum-ls.1.md documents the Geom column (matching the code header, not Geometry).
lsm="$(cat "$ROOT/man/tum-ls.1.md")"
assert_contains "$lsm" '**Geom**' "man tum-ls: documents the 'Geom' column (matches code)"
assert_not_contains "$lsm" 'Geometry' "man tum-ls: no stale 'Geometry' header"

# perl port version matches bash (no -perl dev suffix leaked to users). Since
# the perl split, $TUM_VERSION is `our` in lib/perl/core.pl (was `my` in the
# monolithic bin/tum.pl); search both, accept either keyword.
perl_v="$(grep -Eh '^\s*(my|our) \$TUM_VERSION' "$ROOT/bin/tum.pl" "$ROOT/lib/perl/core.pl" 2>/dev/null | head -1 | sed -E 's/.*"([^"]*)".*/\1/')"
bash_v="$(grep -E '^_TUM_VERSION=' "$ROOT/lib/core.sh" 2>/dev/null | head -1 | sed -E 's/.*"([^"]*)".*/\1/')"
[[ -z "$bash_v" ]] && bash_v="$(grep -Eh '^\s*(TUM_VERSION|_TUM_VERSION)=' "$ROOT"/lib/*.sh "$ROOT"/bin/tum 2>/dev/null | head -1 | sed -E 's/.*"([^"]*)".*/\1/')"
assert_eq "$bash_v" "$perl_v" "perl version matches bash (no -perl suffix)"

exit 0
