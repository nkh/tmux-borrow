#!/usr/bin/env bash
# examples/quickstart.sh — get tmux-borrow running in under a minute.
#
# Run it FROM INSIDE a tmux session (tum drives tmux panes):
#     tmux new -s try
#     ./examples/quickstart.sh
#
# What it does (and nothing more):
#   - checks tmux >= 3.2 and that `tum` is on PATH
#   - drops three starter utilities into ~/.config/tum/ (only if absent)
#   - wires the chooser with ZERO extra installs when no tpick/fzf is present
#     (points the live tmux server's @tum-chooser at the built-in tum-chooser)
#   - prints the first commands to try
# Writes nothing outside ~/.config/tum/ and the live tmux server's @tum-chooser option.
set -uo pipefail
die() { echo "quickstart: $*" >&2; exit 1; }

command -v tmux >/dev/null || die "tmux not on PATH (need >= 3.2). Install tmux first."
command -v tum  >/dev/null || die "tum not on PATH. Run 'make install', or from a checkout: export PATH=\$PWD/bin:\$PWD/scripts:\$PATH"
tumbin="$(command -v tum)"; bindir="$(dirname "$tumbin")"

[[ -n "${TMUX:-}" ]] || echo "  ! not inside tmux — open one first:  tmux new -s try   (then re-run)"
tmux -V 2>/dev/null | grep -qE '3\.[2-9]|[4-9]\.|3\.[1-9][0-9]' \
  || echo "  ! tmux $(tmux -V 2>/dev/null) — tmux-borrow needs >= 3.2 (display-popup)."

echo "==> starter utilities in ~/.config/tum/ (created only if absent)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/tum"; mkdir -p "$CFG"
mkutil() { local name="$1" f="$CFG/$1.util"; shift
  if [[ -e "$f" ]]; then echo "  $name.util exists — left as-is"; return; fi
  printf '%s\n' "$@" > "$f"; echo "  wrote $name.util"; }
mkutil scratch 'command: bash' 'slot: 1'
mkutil top     'command: top'  'slot: 2'
mkutil logs    'command: tail' 'args: -n 200 -f {{file}}' 'input: file' 'cwd: /var/log' 'slot: l'

echo "==> chooser (only the bare 'tum borrow' menu needs one; NAMED commands need none)"
if command -v tpick >/dev/null 2>&1; then
  echo "  tpick on PATH — tum uses it for previews + multi-select."
elif command -v tum-chooser >/dev/null 2>&1; then
  echo "  tum-chooser on PATH — built-in chooser (fzf if present, else a numbered list)."
else
  cand=""
  for c in "$bindir/../lib/tum/tum-chooser" "$bindir/../scripts/tum-chooser" ./scripts/tum-chooser; do
    [[ -x "$c" ]] && { cand="$c"; break; }; done
  if [[ -n "$cand" ]] && [[ -n "${TMUX:-}" ]]; then
    if tmux set-option -g @tum-chooser "$cand" 2>/dev/null; then
      echo "  set @tum-chooser -> $cand for this tmux server (no extra install, no root)."
      echo "  make permanent in tmux.conf:   set-option -g @tum-chooser $cand"
    else
      echo "  couldn't set @tum-chooser — install tpick (github.com/nkh/tpick) or fzf for the menu."
    fi
  else
    echo "  no chooser found. Named commands ('tum borrow scratch') still work — no picker needed."
    [[ -z "${TMUX:-}" ]] && echo "  (re-run inside tmux to wire the built-in chooser)"
    echo "  for the bare 'tum borrow' menu: install tpick (github.com/nkh/tpick) or fzf."
  fi
fi

conf=""
for c in "$bindir/../share/tum/tum-bindings.conf" "$bindir/../scripts/tum-bindings.conf" ./scripts/tum-bindings.conf; do
  [[ -f "$c" ]] && { conf="$c"; break; }; done

cat <<EOF

==> ready. Inside tmux, try (one at a time):
    tum borrow scratch     # a bash pane beside this one (slot 1)
    tum flip 1             # hide it — the shell keeps running
    tum flip 1             # show it again — same process, same history
    tum borrow top         # a process monitor beside you (slot 2)
    tum borrow --new logs           # prompts for a file (try syslog or auth.log), then tails it
    tum flip l             # hide/show the log tail (it keeps its position)
    tum position left      # move the shown borrowed pane; the process survives
    tum ls                 # every borrowed pane + its state
    tum close              # kill the focused borrowed pane
    tum bindings         # print the key bindings
EOF
if [[ -n "$conf" ]]; then
  printf '\n    keys (this tmux server):  tmux source-file %s\n    permanent in tmux.conf:   source-file %s\n' "$conf" "$conf"
fi
echo
