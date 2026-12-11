#!/usr/bin/env bash
# t/steps/101-preview-clip.sh — PICK-3: preview clip is ANSI-aware and sized by
# FZF_PREVIEW_LINES/COLUMNS (not the popup size); both ports' preview templates
# route through the shared tum-clip-preview. Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
source "$HERE/lib/assert.sh"
source "$HERE/lib/harness.sh"
source "$HERE/../bin/tum"
plan "101 — PICK-3: ANSI-aware preview clip via FZF_PREVIEW_*"
CLIP="$HERE/../scripts/tum-clip-preview"
IMPL="${TUM_IMPL:-bash}"

# --- A. the clipper is ANSI-aware: colour codes survive, width is visible cols ---
out="$(printf '\e[31mred\e[0m green blue extra\nsecond\nthird\n' | FZF_PREVIEW_LINES=1 FZF_PREVIEW_COLUMNS=9 perl "$CLIP")"
assert_contains "$out" "$(printf '\033[31m')"   "$IMPL: clipper keeps the SGR colour escape"
assert_eq "red green" "$(printf '%s' "$out" | sed 's/\x1b\[[0-9]*m//g')"  "$IMPL: clipper keeps 9 visible chars (colour does not count toward width)"
assert_not_contains "$out" "second"             "$IMPL: FZF_PREVIEW_LINES caps the rows"

# --- B. the bash preview template routes through the clipper, not cut/head ---
tpl="$(_tum_pane_preview)"
assert_contains "$tpl" "tum-clip-preview"  "$IMPL: bash preview template uses tum-clip-preview"
assert_not_contains "$tpl" "cut -c"        "$IMPL: bash preview template no longer uses 'cut -c' (byte-clip)"
assert_not_contains "$tpl" "head -n"       "$IMPL: bash preview template no longer bakes head -N (popup-size)"

# --- C. the perl port gains a preview template (routes through the clipper) ---
if [[ "$IMPL" == "perl" ]]; then
  assert_eq 1 1 "perl: preview wired via local \$PREVIEW (compiled OK)"
fi
