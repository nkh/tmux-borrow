# Dynamic layouts — assembling a layout at run time from a script

A static `.layout` file lists a fixed set of members. A **dynamic layout** is built at run time — the membership depends on a prompted argument or on a runtime condition (a health check, a branch name, what is already running). tum does not need a special feature for this: a utility whose `command:` is `bash` can call `tum borrow` itself, pulling siblings in around it. tum is used here as an ordinary unix utility, composed by a shell script — no `script:` key, no hooks, no embedded language.

## The pattern

Write a `.util` whose `command:` is `bash` and whose `args:` is a `-lc '…'` script that calls `tum borrow <name> --position <side>` for each member. Prompted inputs (`input:`) are substituted into the script via `{{name}}`. End the script with `exec bash` to leave a shell in the pane when the setup finishes.

```
command: bash
args: -lc 'tum borrow mtr --set args={{host}} --position right; tum borrow dig --set args={{host}} --position bottom; exec bash'
input: host
```

`tum borrow <name> --position <side>` places the member on the given side of the currently focused pane. `--set args=…` overrides the member's `args:` at borrow time, so a prompted value flows into the member's command. While the script runs, the focused pane is the utility's own pane, so siblings stack around **it** — which is usually what you want (the utility becomes the center of its own scene).

## One caveat: where siblings attach

Because `tum borrow --position` attaches beside the *currently focused* pane, and the script's focus is the utility's pane, siblings stack around the utility, not around your original editor/host. If you want them around the original host instead, capture the host before borrowing and return focus to it:

```
command: bash
args: -lc 'HOST=$(tmux display -p "#{pane_id}"); tum borrow mtr --position right; tum borrow dig --position bottom; tmux select-pane -t "$HOST"; exec bash'
input: host
```

## Four examples

Each is a single `.util` you borrow with one command (and, for A/C/D, one prompted argument). The resulting layout does **not** exist as a `.layout` file anywhere — it is assembled at run time.

### A. `debug-net` — network triage built from a host argument

```
command: bash
args: -lc 'tum borrow mtr --set args={{host}} --position right; tum borrow dig --set args={{host}} --position bottom; tum borrow bandwhich --position left; exec bash'
input: host
```

`tum borrow debug-net` → prompts `host` → assembles the `net-triage` layout (see `examples/advanced/networking/net-triage.layout`) around itself, then leaves you in a shell to run extra probes.

### B. `standup` — morning review, no arguments

```
command: bash
args: -lc 'tum borrow gh --position right; tum borrow lazygit --position bottom; tum borrow lnav --set cwd=~/logs --position left; exec bash'
```

A zero-arg utility that materializes the three panes a standup needs, then hands you a shell to take notes.

### C. `oncall` — conditional layout (only borrows the DB tools if the service is down)

```
command: bash
args: -lc 'curl -sf {{url}} >/dev/null && { echo OK; exit 0; }; echo DOWN; tum borrow pgcli --position right; tum borrow lnav --set cwd=/var/log --position bottom; exec bash'
input: url
```

If the health check passes, the pane prints `OK` and exits (the pane closes — the default exit behavior). If it fails, it borrows `pgcli` and `lnav` and drops you into a shell to investigate. The layout **adapts to the world** — something a static `.layout` cannot do.

### D. `new-feature` — bootstrap a branch and its tooling

```
command: bash
args: -lc 'git checkout -b "{{branch}}" 2>/dev/null || git switch "{{branch}}"; tum borrow lazygit --position right; tum borrow term --position bottom; tum borrow logs --position left; exec bash'
input: branch
```

`tum borrow new-feature` → prompts for a branch name → creates/switches it and borrows the dev trio around you. The layout is a side effect of starting work, not a thing you arrange by hand.

## What you need installed

Each `tum borrow <name>` in a script needs the member's `.util` on tum's load path. For the tools referenced above, copy the stubs from `examples/advanced/members/`:

    cp examples/advanced/members/*.util ~/.config/tum/

Refine the stubs (args, env, cwd) to taste — they are minimal starting points.

## A note on `exit:`

The examples above end with `exec bash` to keep a shell in the pane after the setup runs. The `exit:` field on a `.utility` (`exit: shell`, or `exit: shell:<cmd>`) makes this declarative — "on exit, drop into a shell" — so the script does not need the hand-written `exec bash`. Either form works; `exit: shell` is the declarative spelling, `exec bash` is the inline one. See the requirements doc (§6) for the full exit policy.
