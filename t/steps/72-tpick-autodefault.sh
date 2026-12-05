#!/usr/bin/env bash
# t/steps/72-tpick-autodefault.sh — Step 7 (issue 18): tpick auto-defaults to
# the binary on PATH (zero config), and @tum-popup-size is wired (was a no-op).
#
# This is a source-level drift test: it greps the code + man pages for the
# issue-18 invariants. The runtime behavior (tpick actually launches when on
# PATH, popup-size actually sizes the popup) needs tmux + tpick installed and
# is verified by the picker step tests; this test keeps the code from drifting
# back to "tpick is opt-in" or "popup-size is a no-op".
#
# Run:  make test-72-tpick-autodefault   (pure grep; does not need tmux)
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"

plan "72 — tpick auto-default + @tum-popup-size wired (issue 18)"

ROOT="$(cd "$HERE/.." && pwd)"

# bash: tum_picker auto-defaults to `tpick` on PATH when TPICK/@tum-picker unset.
bash_picker="$(sed -n '/^tum_picker()/,/^}/p' "$ROOT/bin/tum" "$ROOT/lib/core.sh" $ROOT/lib/cmd/*.sh)"
assert_contains "$bash_picker" 'command -v tpick' "bash tum_picker: tpick PATH auto-default"

# bash: _tum_popup_size reads @tum-popup-size (was a no-op).
bash_psize="$(sed -n '/^_tum_popup_size()/,/^}/p' "$ROOT/bin/tum" "$ROOT/lib/core.sh" $ROOT/lib/cmd/*.sh)"
assert_contains "$bash_psize" '@tum-popup-size' "bash _tum_popup_size: reads @tum-popup-size"

# perl: the picker auto-defaults to tpick via can_run("tpick"). Since the perl
# split, _tpick_run lives in lib/perl/core.pl (fall back to a monolithic
# bin/tum.pl for older checkouts).
perl_picker="$(sed -n '/sub _tpick_run/,/^}/p' "$ROOT/bin/tum.pl" "$ROOT/lib/perl/core.pl" $ROOT/lib/perl/cmd/*.pl)"
[[ -z "$perl_picker" ]] && perl_picker="$(sed -n '320,345p' "$ROOT/bin/tum.pl")"
assert_contains "$perl_picker" 'can_run("tpick")' "perl picker: tpick PATH auto-default"

# man/tum.1.md no longer claims the imaginary "80x60 percent" default.
tum1="$(cat "$ROOT/man/tum.1.md")"
assert_not_contains "$tum1" '80x60' "man tum.1: no imaginary 80x60 popup default"

# man/tum-config.1.md documents the auto-default + marks popup-size honored.
cfg1="$(cat "$ROOT/man/tum-config.1.md")"
assert_contains "$cfg1" 'auto-defaults to `tpick`' "man tum-config: tpick auto-default documented"
assert_contains "$cfg1" 'popup-size' "man tum-config: popup-size listed"
assert_contains "$cfg1" 'no-op' "man tum-config: no-op keys marked"

exit 0
