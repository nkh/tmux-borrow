#!/usr/bin/env bash
# t/steps/25-chooser.sh — Step 6.1: the chooser (scripts/tum-chooser + integration).
# A no-name borrow routes through the chooser. With an @tum-chooser script
# installed, the core runs it (contract: <prompt> <items> <out>); with no script,
# the core's numbered-list fallback reads the choice from stdin. A cancelled
# chooser (non-zero exit, empty output) leaves state unchanged.
# Run:  make test-25-chooser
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

plan "25 — chooser (scripts/tum-chooser + integration)"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\n' > "$XDG/tum/logs.util"
tum_ensure_hidden
first_def="$(tum_defs_list | head -1)"
S="s25$$"
_tm new-session -d -s "$S" -x 200 -y 50

# a mock chooser that always picks the first item (deterministic, no TTY needed)
mock_pick="$(mktemp)"; cat > "$mock_pick" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$(head -1 "$2")" > "$3"; exit 0
EOF
chmod +x "$mock_pick"
# a mock chooser that cancels (non-zero, empty output)
mock_cancel="$(mktemp)"; cat > "$mock_cancel" <<'EOF'
#!/usr/bin/env bash
: > "$3"; exit 1
EOF
chmod +x "$mock_cancel"

cleanup_opt() { _tm set-option -gu @tum-chooser 2>/dev/null || true; }

# --- A: an @tum-chooser script is installed -> it makes the pick ----------------
hostA="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n a)"
export TUM_TARGET_PANE="$hostA"
_tm set-option -g @tum-chooser "$mock_pick"
pane="$(printf '\n' | cmd_borrow)"   # no-name; mock picks the first def
assert_eq "$first_def" "$(tum_state_get "$pane" util)" "chooser script present: borrows the picked utility"
cleanup_opt

# --- B: the shipped scripts/tum-chooser (fzf absent -> numbered fallback) -------
hostB="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n b)"
export TUM_TARGET_PANE="$hostB"
_tm set-option -g @tum-chooser "$HERE/../scripts/tum-chooser"
pane="$(printf '1\n' | cmd_borrow 2>/dev/null)"
assert_eq "$first_def" "$(tum_state_get "$pane" util)" "shipped chooser numbered fallback: pick 1 borrows the first"
cleanup_opt

# --- C: no chooser script at all -> the core's numbered-list fallback -----------
hostC="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n c)"
export TUM_TARGET_PANE="$hostC"
cleanup_opt   # ensure @tum-chooser is unset; tum-chooser is not on PATH here
pane="$(printf '1\n' | cmd_borrow 2>/dev/null)"
assert_eq "$first_def" "$(tum_state_get "$pane" util)" "core numbered fallback (no chooser installed): pick 1 borrows"
# the core printed a numbered list to stderr
errf="$(mktemp)"; printf '1\n' | cmd_borrow 2>"$errf" >/dev/null
assert_contains "$(cat "$errf")" "1)" "core fallback prints a numbered list"

# --- D: a cancelled chooser leaves state unchanged -----------------------------
hostD="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n d)"
export TUM_TARGET_PANE="$hostD"
_tm set-option -g @tum-chooser "$mock_cancel"
before="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
rc=0; printf '\n' | cmd_borrow >/dev/null 2>&1 || rc=$?
if [[ "$rc" -ne 0 ]]; then ok "cancelled chooser exits non-zero"; else fail "cancelled chooser should exit non-zero"; fi
after="$(_tm list-panes -a -F '#{pane_id}' | wc -l)"
assert_eq "$before" "$after" "cancelled chooser: no pane created (state unchanged)"
cleanup_opt

_tm kill-session -t "$S" 2>/dev/null || true
_tm kill-session -t "$(tum_hidden_session)" 2>/dev/null || true
rm -rf "$XDG" "$mock_pick" "$mock_cancel" "$errf"