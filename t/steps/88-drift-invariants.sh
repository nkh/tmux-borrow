#!/usr/bin/env bash
# t/steps/88-drift-invariants.sh — D5: lock the 0.10.0 cross-cutting invariants.
# completion in sync; config-schema "honored" keys are really read; no leftover
# --new (borrow) / --focus (swap); schema status array matches the order array.
#
# Run:  make test-88-drift-invariants
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$HERE/.."
source "$HERE/lib/assert.sh"
plan "88 — 0.10.0 drift invariants (D5)"

# --- A. the checked-in completion matches the generator ---
bash "$ROOT/scripts/gen-completion.sh" --check >/dev/null 2>&1
assert_eq 0 $? "A: tum-completion.bash is in sync with gen-completion.sh"

# --- B. every config key marked "honored" is actually referenced in bin/tum ---
order="$(sed -n 's/^_TUM_CFG_ORDER=(//p' "$ROOT/bin/tum" | tr -d ')')"
status="$(sed -n 's/^_TUM_CFG_STATUS=( *//p' "$ROOT/bin/tum" | tr -d ')')"
read -ra O <<<"$order"; read -ra S <<<"$status"
assert_eq "${#O[@]}" "${#S[@]}" "B: schema order/status arrays have the same length"
i=0; bad=""
for k in "${O[@]}"; do
  if [[ "${S[i]}" == "honored" ]] && ! grep -q "@tum-$k" "$ROOT/bin/tum"; then
    bad+="$k "
  fi
  i=$((i+1))
done
assert_eq "" "$bad" "B: every honored key is referenced as @tum-<key> in bin/tum"

# --- C. no leftover --new (borrow) / --focus (swap) from the 0.10.0 rewrites ---
# borrow's old `-n|--new) owned=1` and swap's old `--focus|-f) focus=1` are gone.
assert_eq 0 "$(grep -cE '\-\-new\) owned=1|\-n\|\-\-new\) owned' "$ROOT/bin/tum")" "C: no --new/owned in borrow (renamed to --owned)"
assert_eq 0 "$(grep -cE '\-\-focus.*focus=1' "$ROOT/bin/tum")" "C: no --focus in swap (dropped, issue 16)"

# --- D. the man-page sources exist for the core commands ---
for c in tum borrow flip toggle swap close ls config; do
  [[ "$c" == "tum" ]] && f="tum.1.md" || f="tum-$c.1.md"
  [[ -f "$ROOT/man/$f" ]] && ok "D: man/$f exists" || fail "D: man/$f missing"
done
