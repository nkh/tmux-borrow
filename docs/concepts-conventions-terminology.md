# tum — Concepts, Conventions, and Terminology

A reference for the ideas, rules, and vocabulary tum is built on. Read this once and the man pages (`tum-<cmd>(1)`, `tum-formats(5)`, `tum-session(7)`, `tum-keymap(5)`) become self-explanatory. This document is the shared backbone; the per-command pages defer to it for anything general.

---

## 1. Core concepts

**Pane.** A tmux pane. tum identifies one by its tmux id (`%5`). Most tum commands act on "the focused pane" or a pane resolved by name/slot.

**Host.** The pane a utility is borrowed *beside*. A shown borrowed pane has `@tum-host = <host pane id>`; a hidden (parked) pane has `@tum-host = ""`. The host is the anchor — flipping hides the utility *off* the host window and showing rejoins it *beside* the host. A host with no borrowed pane is just an ordinary shell.

**Utility.** A reusable, named thing you attach beside a host: `htop`, `logs`, `top`. Defined by a `<name>.util` file (`~/.config/tum/<name>.util`) with a `command:`, optional `args:`, `cwd:`, env, `slot:`, etc. (see `tum-formats(5)`). A utility is *instantiated* by `tum borrow`; the running pane is an *instance*. One utility can have several instances (two `tum borrow --run htop`).

**Layout.** A multi-pane group defined by a `<name>.layout` file: a tree of `member` directives (`anchor=`, `side=`, `size=`, `reuse=`, `command=`). Borrowed as a unit with `tum borrow <layout>`; all members attach at their declared positions. Every member of a layout shares one **group slot** (`<gid>:<gslot>`), so one flip handle toggles them together.

**Slot (tag).** A single character (`0`-`9`, `a`-`z`) stored in `@tum-slot`, globally unique. It is the flip-flop handle: `tum flip 1` toggles whatever pane is tagged `1`. Auto-assigned on conflict; set explicitly with `tum borrow --tag` or `tum tag`. (Earlier docs called this `slot:`; `--tag`/`--slot` are aliases. A layout's group slot is separate from a member's own slot.)

**Namespace.** A prefix on a layout: `dev` over `dev:top`, `dev:logs`. The `@tum-layout` field is `<namespace>:<group-slot>` (e.g. `dev:5`); a bare namespace (`dev`) matches the whole group. Lets two layouts reuse the same utility names without colliding.

**Pool vs owned.** Where an instance can be reused from:
- **Pool** (default) — `@tum-home = ""`; any host may flip it in. The shared library model.
- **Owned** — `@tum-home = <host>`; only that host can flip it back. A per-host private copy (`tum borrow --owned`, `tum toggle`).

**Push stack.** A LIFO stack of panes (`@tum-push = <seq>`). `tum push` detaches a pane onto it (host cleared); `tum pop` reattaches the top to the current host. Use it to assemble a working set across sessions without a layout file.

**Stash.** *See §3.* A detached tmux session where hidden panes live. The mechanism that makes hide/show preserve the process.

---

## 2. The two implementations (parity)

tum ships as two ports that speak the same protocol:

- **Bash** — `bin/tum` + `lib/core.sh` + `lib/cmd/*.sh`. The default.
- **Perl** — `bin/tum.pl`. A port whose `cmd_*` logic is verified against bash by the test suite (`make test` vs `make test-perl` run the *same* steps; parity is enforced).

Both read and write the **same `@tum-*` pane options**, so a pane created by one port is fully manageable by the other. The only thing that differs is the command entry-point logic; the state/tmux helpers are shared in the test harness. **Conventions below apply to both.**

---

## 3. The stash design

### What it is and why

tmux has no "hide this pane" primitive — a pane is always in some window of some session. To hide a borrowed pane *without ending its process*, tum **moves it into a detached session** (a "stash") with `tmux move-pane`, and moves it back with `tmux join-pane` when you flip it in. The process keeps its pid, its state, its scrollback; only its location changes. `tum flip` is thus "move out, move back" — never "stop, respawn".

Each managed pane records its lot in `@tum-session`, so tum always knows where a hidden pane lives (and `tum ls` shows it).

### The lots

- **The default lot** — `tum-hidden` (configurable via the `hidden-session` config key / `TUM_HIDDEN_SESSION`; the runtime derives it). Every plain hidden utility parks here. Created at 200×100 with `window-size manual` so a parked pane is never "too small" to move.
- **Per-host toggle lots** — `tum-toggle-<host>`, one per host that used `tum toggle`. A toggle side-pane parks in its host's lot, separate from the pool, so `tum flip` (which scans the pool) leaves it alone and only `tum toggle` cycles it.
- **User-named lots** — `<name>` (e.g. `monitoring`), created by `--session <name>` (§6). A utility borrowed with `--session monitoring` lives there; an adopted pane can be parked there.

### Rules the design follows

1. **A lot is a tmux session tagged `@tum-managed 1`.** tum discovers its own lots by that tag; it never touches a session it did not create.
2. **Lots are sized 200×100 with `window-size manual`.** So `move-pane`/`join-pane` never fail with "pane too small"; parking is reliable.
3. **A hidden pane has `@tum-host = ""` and `@tum-session = <lot>`.** Hidden = no host, recorded lot. Shown = `@tum-host = <host>`.
4. **Hide captures geometry first** (`@tum-geometry = WxH`); show restores it. So a pane returns at the size it left.
5. **A lot is reaped when it has no managed panes** (`tum_kill_if_empty`). An empty `tum-hidden` after the last flip-out is reaped; it is recreated on the next park. Lots do not accumulate.
6. **The literal `toggle` is never a lot name** (`--session toggle` is rejected everywhere) — it collides with `tum-toggle-<host>`.
7. **The process is never restarted by tum.** Only moved. (A utility may exit on its own; the `exit:` policy — `close`/`keep`/`keep:failed`/`shell` — decides what happens to the pane then.)

### On the name "stash"

"Stash" is evocative but imperfect: a stash is where *cars you will drive again* sit, which fits, but it also suggests a flat, unordered dump (real stashes are not LIFO, not per-owner, not reaped when empty). tum's lots are structured (per-host, per-purpose, auto-reaped). Better-fitting names, in rough order of how well they match the mechanism:

- **stash** / **the stash** — short, implies "put away, retrieve unchanged", matches the hide/show intent. Lends itself to "stash a pane", "unstash".
- **dock** / **docking session** — a pane is "docked" (berthed) and "undocked" back beside the host; implies a structured berth, not a dump.
- **vault** — emphasizes "kept safe, unchanged"; good for the "process survives" guarantee, slightly heavy.
- **backstage** — vivid for a terminal UI ("utilities wait backstage, enter on cue"); evocative but less literal.
- **shelf** / **the shelf** — "put it on the shelf, take it down later"; simple, matches LIFO-ish retrieval.
- **cold storage** / **holding session** — accurate but clinical.

The session *names* (`tum-hidden`, `tum-toggle-<host>`, user-named) would not change — only the concept's label in docs. **Recommendation:** adopt **stash** for the concept (and `tum-hidden` becomes "the default stash"), keeping the session names as-is. It is short, matches intent, and reads naturally as a verb ("stash the pane", "it's in the monitoring stash"). This document uses "stash" throughout for continuity with the existing man pages; a rename is a one-pass doc edit if you adopt the new term.

---

## 4. The state model

tum stores a pane's tum-state on the pane itself, as tmux **pane options** `@tum-<field>` (not in a separate database). This is the protocol both ports speak. Fields (see `tum-formats(5)` for the full list):

| Field        | Meaning                                                          |
| ---          | ---                                                              |
| `util`       | utility name (or `adopt-<pane>` for anon adopt)                  |
| `host`       | host pane id when shown; `""` when hidden                        |
| `home`       | owner host (`""` = pool)                                         |
| `slot`       | the flip tag (`0`-`9`, `a`-`z`)                                  |
| `layout`     | `<namespace>:<group-slot>` for layout members; `""` otherwise   |
| `session`    | the stash the pane parks into                              |
| `geometry`   | `WxH` captured on hide, restored on show                         |
| `position`   | last side set by `tum position` (sticky rejoin side)             |
| `push`       | push-stack sequence number (empty = not on stack)                |
| `src`        | provenance: `defined` / `adhoc` / `adopted-anon` / `adopted-named` / `adopted-window` |
| `parkhost`   | the host that parked a hidden pane (for the status glyph)        |
| `exit`       | exit policy: `close` / `keep` / `keep:failed` / `shell`          |

A pane with no `@tum-util` is **unmanaged** (an ordinary shell); tum ignores it. `tum break` wipes all `@tum-*` (a pane promoted to its own window leaves the managed set).

### The public string API

A pane's state is also exposed as a single `tum:` string: `tum:<field>=<value>;<field>=<value>;…` (parsed by `tum_state_field`). This is why names reject `;` and `=` (§5) — they would corrupt that string.

---

## 5. Conventions

### Naming and validation

`@tum-*` values that are user-supplied (utility name, `--tag`/`--slot`, `--set` values, `--session` name) are validated before they are stamped:
- **No control characters** (including the unit separator `\x1f` that the scan splits on, and tab/newline).
- **No `;` or `=`** — they corrupt the `tum:field=value;` string API.
- The `--session` literal `toggle` is rejected (ambiguous with `tum-toggle-*`).

On rejection: exit 2, nothing stamped.

### Exit codes

- `0` — success (the action ran; for borrow/flip/etc. the result pane id is on stdout unless silent).
- `1` — a soft failure: nothing matched, a pane was not found, an action was a no-op, or the user cancelled a picker. Often **silent** (no message) — the exit code is the signal.
- `2` — a usage/validation error: unknown option, bad value, mutually exclusive flags, `--session`/`--pane` on a command that does not take it. Always precedes any tmux mutation; state is left consistent.

### Verbosity and silence

tum is designed to run from **tmux key bindings**, where stderr is lost. So the default is **silent on success** (no narration) and **silent on soft failure** (the exit code is the signal). Errors surface under:
- `-v` / `--verbose`, or the persistent `@tum-verbose on` config — prints to stderr.
- `--popup` (or already inside a `display-popup`, `TUM_IN_POPUP=1`) — shows the message in a tmux popup so a binding-triggered error is visible.

`-v` = verbose. `-V` = version (top-level only: `tum -V` prints the version; `tum borrow -V` is an error, per spec). There is no `--versions` plural.

### Position-independent option parsing

Global options may appear **before or after** the command token — `tum --session X borrow top` is the same as `tum borrow top --session X`. The recognized globals are: `--session`, `--pane`, `--pane-id`, `--popup-size`, `--position`, `--no-popup`, `--picker`, `--color`, `--color=`, `-v`/`--verbose`, `-d`/`--dry-run`. `--pane` *index* targets a pane by its 0-based index in the current window (resolved via `list-panes`); `--pane-id` *%id* targets the stable tmux pane id. Both are accepted by `adopt`, `flip`, `push`, `pop`, `break`, `position`, `tag`, and `close`; the index is window-local (a hidden pane leaves the window, so use `--pane-id` for hidden panes). A literal `--` ends option parsing: everything after it is kept verbatim (so `tum borrow -- htop --session X` passes `--session X` to the adhoc command, not to tum). Command-owned flags are **not** stripped globally: `--popup` (bindings), `--picker` (close/select/swap), `--json` (save) have command-specific meanings and stay with the command's own parser.

---

## 6. The `--session` flag and the scoping limitation

`--session <name>` names a **stash session**; tum ensures it exists (created at 200×100, `@tum-managed`) if it does not. It is a global, position-independent option. The **pane commands** accept it:

- **borrow** — create the utility as a new window in lot `<name>` (hidden there, `@tum-host` empty); `tum flip` brings it to a host. Refuses `--owned` and layouts.
- **adopt** — adopt the pane into lot `<name>`: it leaves the current window and parks hidden there; `tum flip <slot>` returns it. With `--others`, every member parks there.
- **complete** — ensure `<name>` exists, then ensure the target is **visible** beside the host (a missing target is created beside the host — complete never hides).
- **close** — restrict the close to panes parked in `<name>`.
- **restore** — name the rebuilt session `<name>`.
- **flip, toggle, swap, pop, position** — accept `--session` and ensure the lot exists, **but do not re-scope** to it (see below).

Every other command rejects `--session` with `tum <cmd>: --session is not supported`.

### The scoping limitation (deliberate)

`flip`, `toggle`, `swap`, `pop`, `position` accept `--session` and ensure the named lot exists, **but they do not filter their pane scan to that one session.** They scan **every** managed pane (`tmux list-panes -a`). This is intentional:

A hidden pane lives in its own `@tum-session` lot, which is often a *different* session from the one you named. `tum flip logs` must find `logs` **wherever it is parked** — the default `tum-hidden`, a `tum-toggle-<host>` lot, or a user-named lot — and bring it back. `tum swap` picks from hidden panes across **every** lot. If those commands scanned only the named session, a pane parked in another lot would be **invisible** to them — flip could not show it, swap could not bring it in — and the park/unpark mechanism would break.

**Concrete example.** You run:

```
tum borrow top                    # top is created beside the host, parks to tum-hidden on flip
tum flip top                      # hide top -> @tum-session = tum-hidden
tum flip top --session monitoring # ensure 'monitoring' exists, then flip top
```

The third command ensures `monitoring` exists, then flips `top`. `top` was parked in `tum-hidden` (its `@tum-session`), so flip **shows it beside the host** from `tum-hidden` — it does **not** move `top` to `monitoring`. `monitoring` is now an empty lot, guaranteed to exist for a following `tum borrow X --session monitoring`.

**Where panes end up after each `--session` command:**

| Command | After the command, the pane(s) are… |
| --- | --- |
| `borrow --session X` | a new window in session `X`, `@tum-host` empty (hidden in `X`); not visible in the host window. `tum flip` brings it to a host. |
| `adopt --session X` | moved into session `X`, parked hidden there (`@tum-host` empty, `@tum-session = X`); leaves the current window. `tum flip <slot>` returns it. |
| `complete --session X` | the target is **visible beside the host** (shown, or created beside the host if missing — complete never hides). `X` is ensured to exist. |
| `close --session X` | the matched panes **in lot `X`** are closed (gone). Panes in other lots are untouched. |
| `restore --session X` | the rebuilt window's panes are in a fresh session named `X`, each stamped with its recorded `@tum-*` state (managed again). |
| `flip/toggle/swap/pop/position --session X` | the acted-on pane ends where flip/toggle/swap/pop/position would put it normally (hidden into its own `@tum-session` lot, or shown beside the host). `X` is only **ensured to exist** — the pane does **not** move to `X`. |

If you want a pane to *belong* to lot `X` (so flips park it to `X`), create it there with `borrow --session X` or `adopt --session X`. After that, plain `tum flip <name>` parks it to `X` and shows it from `X` — no `--session` needed on flip.

---

## 7. Command semantics (one-liners)

- **borrow** — attach a utility/layout beside the host (reuse a hidden instance, else create). `--bg`/`--session` create hidden in a lot; `--owned` binds to the host; `--new` forces fresh; `--tag`/`--set`/`--position` shape the create.
- **adopt** — make the *current* pane a managed utility (anonymous, named, or `--others` for the whole window). `--session` parks it into a named lot.
- **complete** — idempotent ensure-visible: show a hidden pane, create a missing one, no-op a shown one. Never hides.
- **flip** — toggle a pane shown↔hidden (by slot/name/context). Parks on hide, rejoins on show, restores geometry.
- **toggle** — one-key side-pane: create → hide → show cycle (a per-host `tum-toggle-<host>` lot, not a flip candidate).
- **swap** — exchange the focused pane with a hidden one, preserving the spot.
- **push / pop** — LIFO stack of panes across sessions.
- **position** — reposition a shown pane to a new side (sticky: flip restores it there).
- **break** — promote a pane to its own window (wipes tum state).
- **close** — close managed pane(s) by name/glob/`--pane`/`--session`/`--orphans`/`--all`.
- **restore** — rebuild a window from a `tum save --window` snapshot.
- **save** — snapshot a window (or `--json` state) to a file.
- **tag** — set a pane's slot (`--pane <index>` / `--pane-id <id>` *newtag* or `<ref> <tag>`).
- **select** — switch the client to a pane's window/pane.
- **ls** — list every managed pane (Utility/Host/Home/Type/Slot/Geom/Age/Pane/State, +Session when >1 lot; `--status` filters, `--color` colors).
- **check** — reap orphans/dead panes (`--cleanup`, `--dead`).
- **status** — a pane's state word (or `--bar` aggregate for `status-right`).
- **config** — get/set/list `@tum-*` options, manage definition files.
- **bindings** — the keymap overlay / `tum-bindings.conf`.

---

## 8. Terminology glossary

- **borrow** — attach an instance of a utility beside a host.
- **flip-flop** — hide/show toggle by slot or name.
- **park / unpark** — move a pane into / out of a stash (hide / show).
- **stash** (proposed: **stash**) — a detached `@tum-managed` session where hidden panes live. Lots: `tum-hidden` (default), `tum-toggle-<host>` (per-host), user-named (via `--session`).
- **pool** — the shared library of reusable (non-owned) instances.
- **owned** — an instance bound to one host (`@tum-home = <host>`).
- **orphan** — a shown managed pane whose host pane is dead.
- **adhoc** — a utility run from a command (`tum borrow -- htop`), no `.util` file (`src=adhoc`).
- **defined** — a utility backed by a `.util` file (`src=defined`).
- **anonymous adopt** — `tum adopt` with no name: a temporary, unsaved utility (`src=adopted-anon`).
- **named adopt** — `tum adopt <name>`: captures cmd/args/cwd/env to `<name>.util` (`src=adopted-named`).
- **group slot** — a layout's shared flip handle (`<gid>:<gslot>` in `@tum-layout`); distinct from a member's own `@tum-slot`.
- **namespace** — a layout prefix (`dev:` over `dev:top`); a bare namespace matches the whole group.
- **scoping limitation** — the deliberate rule that `flip`/`toggle`/`swap`/`pop`/ `position` accept `--session` (and ensure the lot) but do not re-scope their scan to one session (§6).
- **parity** — bash and perl ports produce identical behavior on the same inputs (verified by the test suite).

---

## SEE ALSO

`tum`(1), `tum-session`(7), `tum-formats`(5), `tum-keymap`(5), and the per-command pages `tum-borrow`(1) … `tum-status`(1).
