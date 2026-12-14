# Getting Started with tmux-borrow

tmux-borrow (`tum`) parks long-running tools — a shell, `htop`, a log tail, a REPL, a database console — in panes **beside** the one you're working in, then hides them and brings them back **without restarting the process**. Hide a log tail, edit for ten minutes, flip it back: the tail is still where you left it.

This guide gets you there in about two minutes, with **one setup script** and a handful of one-line commands. It assumes nothing you don't already have.

> **Run everything here from inside a tmux session.** `tum` drives tmux panes, so if you're not in tmux yet: `tmux new -s try`. You need tmux ≥ 3.2 and bash 4+. A picker (`tpick` or `fzf`) is **optional** — only the no-argument chooser menu uses one; every command below that *names* a utility works with zero extra installs.

## 1. Install (skip if `tum --help` already works)

```sh
git clone https://github.com/nkh/tum && cd tum
make install                       # tum -> /usr/local/bin;  PREFIX=$HOME/.local to avoid root
```

After `make install`, `tum` is on `PATH` but the built-in chooser (`tum-chooser`) lands in `$PREFIX/lib/tum/`, **off `PATH`** — so the bare `tum borrow` menu has no picker until you point at it. The setup script in step 2 fixes that automatically (one `tmux set-option`, no root, no extra install). Or, for the nicest chooser (previews + multi-select), install [`tpick`](https://github.com/nkh/tpick):

```sh
git clone https://github.com/nkh/tpick && cp tpick/tpick ~/.local/bin/
```

## 2. One-shot setup

From inside tmux, in the repo checkout:

```sh
./examples/quickstart.sh
```

It checks tmux + `tum`, drops three starter utilities into `~/.config/tum/` (only if absent), wires the chooser with zero extra installs, and prints the commands to try. It writes **nothing** outside `~/.config/tum/` and the live tmux server's `@tum-chooser` option. The script is short — read it before you run it (it's reproduced in the [appendix](#appendix-quickstartsh) below).

## 3. Try it

Run these one at a time in a tmux pane, so you can see what each does. Each line is a single command.

```sh
tum borrow scratch     # a bash pane appears beside this one (slot 1)
tum flip 1             # hide it — the shell keeps running, in a hidden session
tum flip 1             # show it again — same process, same command history
tum flip               # no slot: hide a shown thing, or bring back a hidden one (toggles)
tum borrow top         # a process monitor beside you (slot 2)
tum borrow --new logs   # prompts for a file (try syslog or auth.log), then tails it
tum flip l             # hide/show the log tail — it keeps its scroll position
tum position left      # move the shown borrowed pane to the left; process survives
tum tag scratch z      # retag the pane named/tagged 'scratch' to tag z (no need to focus it)
tum ls                 # list every borrowed pane + its state (Type: pool/owned)
tum close --all        # close every managed pane for a clean slate
tum break              # promote the focused borrowed pane to its own window
tum close              # = tum close --multi: pick a pane and kill it
tum bindings           # print the key bindings
```

What just happened: `tum borrow <name>` attaches a utility pane beside the current one (reusing a hidden one if it exists for this host, else creating it). `tum flip <slot>` parks it in a hidden tmux session and brings it back — the process is **moved**, never restarted, so a `top` keeps its sort, a tail keeps its place, a shell keeps its history. `tum close` kills it. `tum ls` shows you everything `tum` manages. `tum break` graduates a borrowed pane into a normal window when you decide you want it full-time.

### Define your own — it's two lines

A utility is one flat `key:value` file in `~/.config/tum/<name>.util` — the **filename is the name**, the only required key is `command`:

```sh
$ cat ~/.config/tum/db.util
command: psql
args: -h localhost -U postgres
cwd: ~/projects/acme
slot: d
```
```sh
tum borrow db          # a Postgres console beside your editor
tum flip d             # hide it while you edit; flip back to resume the same session
```

Need an argument at create time (a file, a host, a query)? Declare it with `input:` and reference it as `{{name}}`. You're prompted **once**, at `tum borrow`, never on re-borrow:

```sh
$ cat ~/.config/tum/logs.util
command: tail
args: -n 200 -f {{file}}
input: file
slot: l
```
```sh
tum borrow --new logs   # type a path at the prompt; it's tailed beside you
tum borrow logs        # later: re-show the SAME tail (no re-prompt, position kept)
```

Any other `key:value` line is an environment variable for the launched process, so database creds, `PAGER`, `LESS`, etc. live right next to the command they belong to. See `man tum-formats` for the full format.

### Borrow several at once: a layout

A layout is a `.layout` file that names utilities and places them around the host in one borrow — no `members:` block, no indentation:

```sh
$ cat ~/.config/tum/dev.layout
editor: anchor=host, side=right,  size=60%
term:   anchor=host, side=bottom, size=20%
```
```sh
tum borrow dev         # editor on the right, term on the bottom — both at once
```

(Assumes `~/.config/tum/editor.util` and `term.util` exist; the starter set gives you `scratch` and `top` to play with — try a `dev.layout` of `scratch: anchor=host, side=right, size=50%` + `top: anchor=host, side=bottom, size=30%`. `examples/multi-utility.layout` is a ready-made three-member layout to copy.)

### No definition file? Create a utility right on the command line

For a one-off you don't need a `.util` file at all. Append `-- <command...>` to `tum borrow` (pool, or `--owned` for an owned instance) and the command runs in a managed pane you can flip / position / close like any utility. Name it before `--` (or `--run`, its synonym), or let it take the command's basename:

```sh
tum borrow --owned -- htop                   # owned utility named 'htop'
tum borrow --owned logs -- tail -F /var/log/syslog   # owned utility NAMED 'logs'
tum borrow -- bash                           # pool bash pane
tum borrow --run bash                        # --run is a synonym for --
tum borrow --owned db -- bash -lc 'psql -h pg -U postgres'   # owned 'db' running psql
```

`examples/adhoc-cli.sh` is a runnable demo of all of these.

### Several utilities shown at once

When two or more utilities are shown in one window, `tum position`, `tum flip`, and `tum close` open a chooser to pick which one — or name it to skip the chooser:

```sh
tum position left logs     # with several shown, reposition 'logs' directly
tum position right         # no name -> chooser picks which to reposition
```

## 4. Keys (optional — deliberate, one command)

The shipped `tum-bindings.conf` is the *suggested* keymap — complete, every verb bound. You may not want all of it, so nothing is live until you register it:

```sh
tum-register-bindings            # menu: take defaults / copy & edit / your own file
tum-register-bindings --defaults # the shipped keymap as-is, right now
```

The manual equivalent is one line in `~/.config/tmux/tmux.conf` (or `~/.tmux.conf`), then reload (`tmux source-file ~/.config/tmux/tmux.conf`):

```sh
source-file /usr/local/share/tum/tum-bindings.conf
```

`tum bindings` lists what is *really registered* on your server (live); `tum bindings --reference` lists the suggested map. The five you'll use most (prefix = `C-b` by default):

| key | action |
| --- | --- |
| `<prefix> t b` | borrow menu (picker) |
| `<prefix> H 1` | flip slot 1 — `H` then a slot key (`0-9`, `a-z`) |
| `<prefix> t x` | close the focused borrowed pane |
| `<prefix> t Tab` | toggle: hide a shown thing, show a hidden one, else create a side shell |
| `<prefix> t ?` | the bindings list (every binding) |

Every binding shells out to the **same `tum` commands** above, so the keys and the CLI cannot drift apart — whatever works in the shell works under a key.

## 5. Where to go next

- `tum --help` — the command index; `tum <cmd> --help` — one command at a time.
- `man tum` · `man tum-formats` (the `.util`/`.layout` format) · `man tum-keymap` (every binding).
- `examples/full-demo.util` — every field exercised, with comments.
- `README.md` — the **core model**: state in a pane option, pool vs owned, hide/close, push/pop, adopt. Reference depth, not a tutorial.
- `docs/requirements.md` — the full spec.








---

## Appendix: `examples/quickstart.sh`

Reproduced so this guide stands alone. Run it from inside tmux: `./examples/quickstart.sh`.

```sh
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

reg=""
for c in "$bindir/../bin/tum-register-bindings" "$bindir/../scripts/tum-register-bindings" ./scripts/tum-register-bindings; do
  [[ -f "$c" ]] && { reg="$c"; break; }; done

cat <<EOF

==> ready. Inside tmux, try (one at a time):
    tum borrow scratch     # a bash pane beside this one (slot 1)
    tum flip 1             # hide it — the shell keeps running
    tum flip 1             # show it again — same process, same history
    tum borrow top         # a process monitor beside you (slot 2)
    tum borrow --new logs   # prompts for a file (try syslog or auth.log), then tails it
    tum flip l             # hide/show the log tail (it keeps its position)
    tum position left      # move the shown borrowed pane; the process survives
    tum ls                 # every borrowed pane + its state
    tum close              # = tum close --multi: pick a pane and kill it
    tum bindings           # what is really registered on this server
EOF
if [[ -n "$reg" ]]; then
  printf '\n    keys (suggested -> live):  %s            # menu: defaults / copy & edit / own file\n    defaults, this server:     %s --defaults\n    the suggested map only:    tum bindings --reference\n' "$reg" "$reg"
fi
echo
```
