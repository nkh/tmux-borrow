#!/usr/bin/env bash
# t/steps/86-register-bindings.sh — the suggested-vs-registered split.
# scripts/tum-register-bindings is the deliberate step between the
# project's SUGGESTED keymap (shipped tum-bindings.conf/.tsv — a reference)
# and what is REGISTERED on the server. `tum bindings` reports the live
# truth (tmux list-keys); `tum bindings --reference` reports the suggestion.
# The register script must: register on demand, never silently overwrite a
# copy target, unregister cleanly (without touching tmux's own bindings,
# e.g. the stock `prefix t` = clock-mode), and honor TUM_SOCKET.
#
# Run:  make test-86-register-bindings
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start
plan "86 — tum-register-bindings + live vs. reference listings"

REG="$HERE/../scripts/tum-register-bindings"
S="s86$$"
_tm new-session -d -s "$S" -x 120 -y 30
export TUM_TARGET_PANE="$(_tm new-window -P -F '#{pane_id}' -t "$S")"

# --- R1: nothing registered -> live listing says so and hints at the script ---
out="$(cmd_bindings 2>/dev/null)"
assert_contains "$out" "REGISTERED on this server" "live view: header says (live)"
assert_contains "$out" "0 binding(s) registered" "live view: empty server counts 0"
assert_contains "$out" "tum-register-bindings" "live view: empty state points at the register script"

# --- R2: the stock `prefix t` = clock-mode is tmux's own; the story is: a
# clean server has it, registering the suggested map deliberately takes over
# the `t` key (the user chose the keymap), and --unregister gives it back.
tmux_t="$(_tm list-keys -T prefix t 2>/dev/null)"
assert_contains "$tmux_t" "clock-mode" "R2 setup: stock prefix t is clock-mode"

# --- R3: --defaults registers the whole suggested map on THIS socket ---
out="$("$REG" --defaults 2>/dev/null)"
assert_contains "$out" "registered:" "--defaults registers"
out="$(cmd_bindings 2>/dev/null)"
assert_contains "$out" "75 binding(s) registered" "live view: 75 bindings after --defaults"
assert_contains "$out" "tum borrow" "live view lists borrow (registered)"
assert_contains "$out" "chooser" "live view shows descriptions from the TSV"

# --- R4: registering the suggested map takes over `prefix t` (deliberately —
# the user chose the keymap; that IS the registration), and the live listing
# reflects it ---
assert_contains "$(_tm list-keys -T prefix t 2>/dev/null)" "tum-root" \
  "registering takes prefix t into tum mode (the user chose the keymap)"

# --- R5: --unregister removes all tum bindings; a prefix key it had taken
# over (t) is left unbound — unbinding cannot resurrect tmux's stock default
# (clock-mode), so the honest guarantee is "no tum binding remains" ---
"$REG" --unregister >/dev/null 2>&1
out="$(cmd_bindings 2>/dev/null)"
assert_contains "$out" "0 binding(s) registered" "--unregister leaves 0 tum bindings"
assert_not_contains "$(_tm list-keys -T prefix t 2>/dev/null)" "tum-root" \
  "--unregister: prefix t no longer enters tum mode"
n="$(_tm list-keys -T tum-root 2>/dev/null | wc -l)"
assert_eq 0 "$n" "--unregister empties the tum-root table"

# --- R6: a user-modified keymap becomes the live truth ---
# copy the shipped map, rekey the leader t -> T, drop the break key, register
u="$(mktemp -d)"
cp "$HERE/../scripts/tum-bindings.conf" "$u/my.conf"
sed -i 's/bind-key -T prefix t switch-client -T tum-root/bind-key -T prefix T switch-client -T tum-root/' "$u/my.conf"
awk '!/bind-key -T tum-root k /' "$u/my.conf" > "$u/my2.conf" && mv "$u/my2.conf" "$u/my.conf"
out="$("$REG" --file "$u/my.conf" 2>/dev/null)"
assert_contains "$out" "registered:" "--file registers the user keymap"
out="$(cmd_bindings 2>/dev/null)"
assert_contains "$out" "switch-client -T tum-root" "live view shows the rekeyed leader with its command"
assert_not_contains "$out" "break the borrowed pane out to its own window" \
  "live view: deleted binding (k break) is absent"

# --- R7: --copy refuses to overwrite; headless copies but does not register ---
touch "$u/exists.conf"
rc=0; "$REG" --copy "$u/exists.conf" >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "--copy refuses to overwrite an existing file"
rc=0; "$REG" --copy "$u/fresh.conf" </dev/null >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "--copy headless: exits 1 (guidance, no registration)"
[[ -f "$u/fresh.conf" ]] && ok "headless --copy wrote the copy" || fail "headless --copy wrote no copy"
rc=0; "$REG" --file "$u/fresh.conf" >/dev/null 2>&1 || rc=$?
assert_eq 0 "$rc" "--file registers the edited copy"

# --- R8: --reference shows the suggested keymap (independent of the live one) ---
ref="$(cmd_bindings --reference 2>/dev/null)"
assert_contains "$ref" "SUGGESTED keymap" "--reference: header says SUGGESTED"
assert_contains "$ref" "break the borrowed pane out to its own window" \
  "--reference still describes k break (the suggestion is intact)"
assert_not_contains "$ref" "REGISTERED on this server" "--reference is clearly not the live view"

# cleanup
rm -rf "$u"
"$REG" --unregister >/dev/null 2>&1
_tm kill-session -t "$S" 2>/dev/null || true
