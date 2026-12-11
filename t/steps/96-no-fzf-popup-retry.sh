#!/usr/bin/env bash
# t/steps/96-no-fzf-popup-retry.sh — the no-fzf picker regression.
#
# ROOT CAUSE this locks down: tpick's --popup REQUIRES fzf. With fzf absent,
# `tpick --popup ...` exits 2 ("--popup requires fzf"). tum used to pass --popup
# on every picker call, so EVERY picker-driven command (`tum borrow --picker`,
# `tum flip` with >=2 shown, `tum flip --picker`, `tum close`, `tum bindings`…)
# got an empty selection and returned 1 — "does nothing". The fix: on tpick exit
# 2, retry once WITHOUT --popup (tpick's numbered-list fallback, or tum's own
# display-popup when a client is attached).
#
# This test uses a fake tpick that mimics the real no-fzf behavior (exit 2 on
# --popup; pick item $TPICK_PICK on the no-popup path) and asserts the retry
# makes the commands succeed end-to-end.
#
# Run:  make test-96-no-fzf-popup-retry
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
plan "96 — no-fzf picker retry (tpick --popup exit 2)"

# fake tpick: exit 2 on --popup (no fzf); otherwise pick item $TPICK_PICK.
fakepick="$(mktemp)"; cat > "$fakepick" <<'EOF'
#!/usr/bin/env bash
items_file=""; pick="${TPICK_PICK:-1}"
for a in "$@"; do
  [[ "$a" == "--popup" ]] && { echo "tpick: --popup requires fzf" >&2; exit 2; }
  [[ "$a" != --* ]] && items_file="$a"
done
[[ -n "$items_file" && -f "$items_file" ]] || exit 0
sed -n "${pick}p" "$items_file"
EOF
chmod +x "$fakepick"
export TPICK="$fakepick"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
# ONLY top.util so item 1 of the picker is unambiguously top.util.
printf 'command: sleep\nargs: 1000\nslot: t\n' > "$XDG/tum/top.util"

S="s96$$"
_tm new-session -d -s "$S" -x 120 -y 40
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
export TUM_TARGET_PANE="$host"

# count managed utility panes bound to $host (shown for this host)
shown_for_host() { _tm list-panes -a -F '#{@tum-host}' | grep -c "^${host}\$"; }

# --- A. tum borrow --picker works via the exit-2 retry (no fzf) ---------------
TPICK_PICK=1 cmd_borrow --picker >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "A: tum borrow --picker succeeds (exit-2 retry, no fzf)"
assert_eq 1 "$(shown_for_host)" "A: borrow --picker loaded top.util (1 shown for host)"

# --- B. second 'top' so flip has >=2 shown (the multi-shown picker path) ------
TPICK_PICK=1 cmd_borrow --run top >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "B: tum borrow --run top succeeds"
assert_eq 2 "$(shown_for_host)" "B: two shown utilities for the host (the picker path)"

# --- C. tum flip (context-aware, 2 shown -> picker) works via the retry ------
# Before the fix this was rc=1 (tpick --popup exit 2 -> empty -> "does nothing").
TPICK_PICK=1 cmd_flip >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "C: tum flip (2 shown) succeeds (exit-2 retry)"
assert_eq 1 "$(shown_for_host)" "C: flip hid one of the two shown panes"

# --- D. tum flip --picker works via the retry --------------------------------
TPICK_PICK=1 cmd_flip --picker >/dev/null 2>&1; rc=$?
assert_eq 0 "$rc" "D: tum flip --picker succeeds (exit-2 retry)"

# --- E. a cancel (tpick exit 0 + empty) is NOT retried as success ------------
# fake exits 0 with empty stdout on the no-popup path -> cancel -> rc 1.
fakecancel="$(mktemp)"; cat > "$fakecancel" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do [[ "$a" == "--popup" ]] && exit 2; done
exit 0
EOF
chmod +x "$fakecancel"
TPICK="$fakecancel" cmd_borrow --picker >/dev/null 2>&1; rc=$?
assert_eq 1 "$rc" "E: a picker cancel stays rc 1 (not retried as success)"

tum_server_kill
