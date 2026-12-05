#!/usr/bin/env bash
# t/steps/78-completion.sh — the auto-generated bash completion matches the dispatcher.
#
# The completion command list used to be hand-written and stale (17 commands vs
# the dispatcher's full set). scripts/gen-completion.sh now generates it from
# _tum_cmd_list (the real registry), so completion can never drift. This step
# regenerates the file in place and asserts every registered command appears,
# plus the new short options (-p, -P, -n).
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "78 — auto-gen completion matches the dispatcher"

gen="$HERE/../scripts/gen-completion.sh"
gen_file="$HERE/../scripts/tum-completion.bash"

# --- C1: regenerate in place, then --check must report in sync (rc 0) ---
bash "$gen" >/dev/null
rc=0; bash "$gen" --check >/dev/null 2>&1 || rc=$?
assert_eq 0 "$rc" "generated completion is in sync with the registry (--check)"

# --- C2: every registered command appears in the generated file ---
content="$(cat "$gen_file")"
while IFS= read -r c; do
  [[ -n "$c" ]] || continue
  assert_contains "$content" "$c" "completion lists command: $c"
done < <(_tum_cmd_list)

# --- C3: the commands that were MISSING before the fix are now present ---
for c in command complete config save swap; do
  assert_contains "$content" "$c" "completion lists '$c' (was missing or new)"
done

# --- C4: the new short options are offered ---
assert_contains "$content" '-p' "completion offers -p (position)"
assert_contains "$content" '-P' "completion offers -P (picker)"
assert_contains "$content" '-n' "completion offers -n (new)"

# --- C5: the generated file is self-syntactic (loads without error) ---
bash -n "$gen_file" && ok "generated completion is syntactically valid" \
                    || fail "generated completion has a syntax error"
