#!/usr/bin/env bash
# t/steps/37-chooser-preview.sh — Step B: tpick integration (preview + multi).
#
# tum_picker wraps tpick: it forwards --preview and --multi, writes the
# selected key(s) to the output file, and falls back to tum_chooser when an
# explicit @tum-chooser override is set or tpick is unavailable.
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
plan() { printf '\n== %s ==\n' "$1"; }
plan "37 — tum_picker / tpick integration (B)"

PP="/home/z/my-project/pane-picker/tpick"

# a fake tpick: records argv to $FAKE_PICK_ARGV, outputs $FAKE_PICK keys
fakepick="$(mktemp)"; cat > "$fakepick" <<'EOF'
#!/usr/bin/env bash
[[ -n "${FAKE_PICK_ARGV:-}" ]] && printf '%s\n' "$@" >> "$FAKE_PICK_ARGV"
[[ -n "${FAKE_PICK:-}" ]] && printf '%s\n' "$FAKE_PICK"
exit 0
EOF
chmod +x "$fakepick"

items="$(mktemp)"; printf 'a\talpha\nb\tbeta\n' > "$items"
out="$(mktemp)"; argv="$(mktemp)"
cleanup() { _tm set-option -gu @tum-chooser 2>/dev/null || true; unset TPICK; }

# --- B1: tum_picker forwards --preview and the template to tpick --------
export TPICK="$fakepick"
export FAKE_PICK_ARGV="$argv"; export FAKE_PICK="a"
tum_picker "pick one" "$items" "$out" 'cat {1}' >/dev/null 2>&1
assert_contains "$(cat "$argv")" "--preview" "B1: tpick got --preview"
assert_contains "$(cat "$argv")" "cat {1}"  "B1: tpick got the preview template"
assert_eq "a" "$(cat "$out")" "B1: selected key written to out"

# --multi is forwarded; multiple keys come back
: > "$argv"; export FAKE_PICK=$'a\nb'
tum_picker "pick some" "$items" "$out" 'cat {1}' --multi >/dev/null 2>&1
assert_contains "$(cat "$argv")" "--multi" "B1: --multi forwarded"
assert_eq $'a\nb' "$(cat "$out")" "B1: multi keys written to out"

# @tum-chooser override wins -> tum_chooser is used, NOT tpick
fakech="$(mktemp)"; cat > "$fakech" <<'EOF'
#!/usr/bin/env bash
printf 'CHOOSER-RAN\n' > "$3"; exit 0
EOF
chmod +x "$fakech"
_tm set-option -g @tum-chooser "$fakech"
: > "$argv"
tum_picker "pick" "$items" "$out" 'cat {1}' >/dev/null 2>&1
assert_eq "CHOOSER-RAN" "$(cat "$out")" "B1: @tum-chooser override wins"
assert_not_contains "$(cat "$argv")" "--preview" "B1: tpick NOT used when @tum-chooser set"
cleanup

# no override, the real tpick (numbered fallback, no fzf) -> works
if [[ -x "$PP" ]]; then
  export TPICK="$PP"
  printf '2\n' | tum_picker "pick" "$items" "$out" 'cat {1}' 2>/dev/null
  assert_eq "b" "$(cat "$out")" "B1: real tpick numbered fallback picks item 2"
  unset TPICK
else
  skip "B1: real tpick numbered fallback (tpick not at $PP)"
fi

# cancellation: the picker returns nothing -> exit 1, empty out
export TPICK="$fakepick"; export FAKE_PICK=""
: > "$out"
rc=0; tum_picker "pick" "$items" "$out" 'cat {1}' >/dev/null 2>&1 || rc=$?
assert_eq 1 "$rc" "B1: cancelled -> exit 1"
assert_eq "" "$(cat "$out")" "B1: cancelled -> empty out"
unset TPICK

# --- B2: _tum_pick uses tum_picker with a pane-capture preview ----------------
S="s37b2$$"; _tm new-session -d -s "$S" -x 100 -y 30
host="$(_tm new-window -P -F '#{pane_id}' -t "$S" -n w)"
c1="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
c2="$(_tm split-window -h -F '#{pane_id}' -P -d -t "$host")"
tum_state_init "$c1" "util" "$host" "" "1" "" "defined" "" ""
tum_state_init "$c2" "util" "$host" "" "2" "" "defined" "" ""
export TPICK="$fakepick"; export FAKE_PICK_ARGV="$argv"; export FAKE_PICK="$c2"
: > "$argv"
picked="$(_tum_pick "name" "$c1" "$c2")"
assert_eq "$c2" "$picked" "B2: _tum_pick returns the picker's selected pane"
assert_contains "$(cat "$argv")" "--preview" "B2: _tum_pick passed --preview"
assert_contains "$(cat "$argv")" "capture-pane" "B2: _tum_pick preview captures the pane"
unset TPICK
_tm kill-session -t "$S" 2>/dev/null || true

# --- B3: _tum_pick_def uses tum_picker with a def-file preview ----------------
XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"; mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\n' > "$XDG/tum/simple.util"
printf 'command: sleep\nargs: 2000\n' > "$XDG/tum/logs.util"
export TPICK="$fakepick"; export FAKE_PICK_ARGV="$argv"; export FAKE_PICK="logs"
: > "$argv"
name="$(_tum_pick_def)"
assert_eq "logs" "$name" "B3: _tum_pick_def returns the picked def name"
av="$(cat "$argv")"
assert_contains "$av" "--preview" "B3: _tum_pick_def passed --preview"
assert_contains "$av" "$XDG/tum" "B3: _tum_pick_def preview points at the defs dir"
assert_contains "$av" "{1}.util" "B3: _tum_pick_def preview cats the .util file"
unset TPICK
# real tpick numbered fallback picks def 1 (logs sorts before simple)
if [[ -x "$PP" ]]; then
  export TPICK="$PP"
  name2="$(printf '1\n' | _tum_pick_def 2>/dev/null)"
  assert_eq "logs" "$name2" "B3: real tpick fallback picks def 1"
  unset TPICK
else
  skip "B3: real tpick fallback (tpick not at $PP)"
fi
rm -rf "$XDG"

# --- B5: popup is always on; --no-popup / TUM_IN_POPUP suppress it (0.9.0) ---
# tum_picker floats --popup by default (tum is tmux-only, no $TMUX check). It
# is forced inline by TUM_NO_POPUP=1 / _TUM_OPT_NO_POPUP=1, or by TUM_IN_POPUP=1
# (no nesting inside an enclosing display-popup).
export TPICK="$fakepick"; export FAKE_PICK_ARGV="$argv"; export FAKE_PICK="a"
saved_tmux="${TMUX:-}"; saved_in="${TUM_IN_POPUP:-}"; saved_nopop="${TUM_NO_POPUP:-}"

: > "$argv"; unset TUM_NO_POPUP TUM_IN_POPUP
tum_picker "pick" "$items" "$out" 'cat {1}' >/dev/null 2>&1
assert_contains "$(cat "$argv")" "--popup" "B5: popup on by default -> --popup forwarded"

: > "$argv"; export TUM_IN_POPUP=1
tum_picker "pick" "$items" "$out" 'cat {1}' >/dev/null 2>&1
assert_not_contains "$(cat "$argv")" "--popup" "B5: TUM_IN_POPUP set -> --popup suppressed (no nesting)"
unset TUM_IN_POPUP

: > "$argv"; export TUM_NO_POPUP=1
tum_picker "pick" "$items" "$out" 'cat {1}' >/dev/null 2>&1
assert_not_contains "$(cat "$argv")" "--popup" "B5: TUM_NO_POPUP=1 -> --popup suppressed"
unset TUM_NO_POPUP
[[ -n "$saved_nopop" ]] && export TUM_NO_POPUP="$saved_nopop" || unset TUM_NO_POPUP
[[ -n "$saved_tmux" ]] && export TMUX="$saved_tmux" || unset TMUX
[[ -n "$saved_in" ]] && export TUM_IN_POPUP="$saved_in" || unset TUM_IN_POPUP
unset TPICK

rm -f "$fakepick" "$fakech" "$items" "$out" "$argv"
