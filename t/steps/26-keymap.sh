#!/usr/bin/env bash
# t/steps/26-keymap.sh — Step 6.2: scripts/tum-bindings.conf keymap.
# Source the shipped bindings in a real tmux server and assert every table and
# binding exists, and that each binding's command maps to the tum CLI command it
# claims to drive (the keymap is a thin layer over the CLI, so they cannot drift).
# Run:  make test-26-keymap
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

plan "26 — tum-bindings.conf keymap"

# source the shipped bindings file (errors here would mean a malformed conf)
src="$HERE/../scripts/tum-bindings.conf"
errf="$(mktemp)"
_tm source-file "$src" 2>"$errf"
if [[ ! -s "$errf" ]]; then ok "bindings source cleanly (no errors)"; else fail "source-file reported errors: $(cat "$errf")"; fi

# every key table exists and has bindings
for tab in tum-root tum-flip tum-layout tum-go tum-config; do
  n="$(_tm list-keys -T "$tab" 2>/dev/null | wc -l)"
  if [[ "$n" -gt 0 ]]; then ok "table $tab exists ($n keys)"; else fail "table $tab missing"; fi
done

# assert a binding exists and its command contains the expected substring
maps() {  # <table> <key> <expected-substring>
  local tab="$1" key="$2" exp="$3" line
  line="$(_tm list-keys -T "$tab" "$key" 2>/dev/null)"
  if [[ -z "$line" ]]; then fail "$tab $key: no binding"; return; fi
  assert_contains "$line" "$exp" "$tab $key -> $exp"
}

# entry paths
maps prefix H "switch-client -T tum-flip"
maps prefix t "switch-client -T tum-root"

# core leaves map to the tum commands
maps tum-root b "tum borrow"
maps tum-root B "tum borrow --run"
maps tum-root x "tum close"
maps tum-root p "tum push"
maps tum-root P "tum pop"
maps tum-root i "tum adopt"
maps tum-root '?' "tum bindings"

# flip-flop sub-table: every slot key runs tum flip <slot>; Enter is context-aware
maps tum-flip 1 "tum flip 1"
maps tum-flip a "tum flip a"
maps tum-flip 9 "tum flip 9"
maps tum-flip z "tum flip z"
maps tum-flip Enter "tum flip"

# all 36 slot keys (0-9, a-z) are bound in tum-flip
slot_count="$(_tm list-keys -T tum-flip 2>/dev/null | grep -c 'run-shell.*tum flip .')"
if [[ "$slot_count" -eq 36 ]]; then ok "tum-flip binds all 36 slot keys (0-9, a-z)"; else fail "tum-flip slot bindings: expected 36, got $slot_count"; fi

# group leaders
maps tum-root l "switch-client -T tum-layout"
maps tum-root g "switch-client -T tum-go"
maps tum-root c "switch-client -T tum-config"

# go sub-table maps to the read-only commands
maps tum-go l "tum ls"
maps tum-go c "tum check"
maps tum-go s "tum status"

# cancel is side-effect free from anywhere
maps tum-root q "switch-client -T root"
maps tum-flip q "switch-client -T root"
maps tum-flip Escape "switch-client -T root"

rm -f "$errf"