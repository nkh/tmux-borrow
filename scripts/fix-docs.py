#!/usr/bin/env python3
"""Fix the remaining documentation errors found by the scrub.

Applies targeted text replacements across design-overview.md, requirements.md,
getting-acquainted.md, and README.md. Each replacement is (old, new) — if old
isn't found, it's reported but doesn't stop.
"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# (file, [(old, new), ...])
FIXES = [
    ("docs/design-overview.md", [
        # L48: slot char-class stale (A3 — tags can be any length)
        ("Each borrowed utility can be bound to a flip slot (`0-9`, `a-z`)",
         "Each borrowed utility can be bound to a flip tag (any length)"),
        # L75: state-model table
        ("| `slot` | flip slot key (`0-9`, `a-z`) |",
         "| `slot` | flip tag (any length); auto-assigned single-char (0-9, a-z) |"),
        # L95: wrong command count
        ("tum has 27 commands (plus `help` and the `clean-up` alias = 29 surface tokens)",
         "tum has 26 commands (plus `help` and the `clean-up` alias = 28 surface tokens)"),
        # L113-115: flip entry stale
        ("- **`tum flip`** \\[*slot*\\] — hide or show the thing bound to a slot; with no\n  slot, act on the focused borrowed pane, the host's single thing, or open a\n  chooser.",
         "- **`tum flip`** \\[*match*...\\] \\[**--picker**\\] \\[**--group**\\] — hide or show a\n  thing by tag or utility name (slot-first resolution). `--picker` forces the\n  popup; `--group` flips a layout namespace."),
        # L116-117: toggle entry stale
        ("- **`tum toggle`** — one-key side-pane: hide a shown thing, show a hidden one,\n  or create a bash side-pane (or the named utility).",
         "- **`tum toggle`** \\[*util*\\] \\[**--run** *cmd*\\] \\[**--hidden**\\] \\[**--name** *n*\\] —\n  one-key side-pane: hide, show, or create. `--run`/`--hidden`/`--name` for ad-hoc."),
        # L127: tag signature stale
        ("- **`tum tag`** *slot* — retag a borrowed pane to a flip slot at runtime; the",
         "- **`tum tag`** *ref* *newtag* — rename a pane's flip tag at runtime (globally unique); the"),
        # L153-155: popup/command aliasing wrong
        ("- **`tum command`** — open a full-screen window with the command picker; pick a\n  command to it bare, then `q`/Esc closes the window.\n- **`tum popup`** — open a `display-popup` menu over every tum command; pick one and it runs. **`tum command`** is the window-based equivalent (a full-screen window that blocks until q/Esc). They are distinct commands, not aliases — `popup` floats, `command` blocks.",
         "- **`tum command`** / **`tum popup`** — open a `display-popup` menu over every tum\n  command; pick one and it runs. Both are aliases for the same popup-based\n  launcher (the window variant was retired in 0.10)."),
    ]),
    ("docs/requirements.md", [
        # L44: wrong command count
        ("tum has **27 registered commands** plus `help` and the `clean-up` alias (29",
         "tum has **26 registered commands** plus `help` and the `clean-up` alias (28"),
        # L49-51: command list not alphabetical (adopt should be first)
        ("`bindings borrow break check cleanup close command complete config\nflip adopt ls pop position push restore save save-window status\nswap tag toggle` (+ `help`, + `clean-up` → `cleanup`).",
         "`adopt bindings borrow break check cleanup close command complete\nconfig flip ls pop position push restore save save-window status\nswap tag toggle` (+ `help`, + `clean-up` → `cleanup`)."),
        # L80: toggle -n/--name conflated + missing C5
        ("  `tum-toggle-<host>` lot, separate from the shared pool. `-n`/`--name`, `-P`/`--picker`.",
         "  `tum-toggle-<host>` lot, separate from the shared pool. `-n`/`--new`,\n  `-P`/`--picker`, `--run`/`--`, `--bg`/`--hidden`, `--name` (ad-hoc)."),
        # L91: tag signature stale
        ("- **`tum tag`** *slot* — retag a borrowed pane to a flip slot at runtime;",
         "- **`tum tag`** *ref* *newtag* — rename a pane's flip tag at runtime (globally unique);"),
        # L130-133: popup/command aliasing wrong
        ("- **`tum command`** — open a full-screen window with the command picker; pick a\n  command to it bare, then `q`/Esc closes the window.\n- **`tum popup`** — open a `display-popup` menu over every tum command; pick one\n  and it runs. (Distinct from `command`: `popup` floats, `command` blocks.)",
         "- **`tum command`** / **`tum popup`** — open a `display-popup` menu over every tum\n  command; pick one and it runs. Both are aliases (window variant retired in 0.10)."),
        # L159: state-model table stale
        ("| `slot` | flip-flop slot key (a digit or letter) |",
         "| `slot` | flip tag (any length) |"),
    ]),
    ("docs/getting-acquainted.md", [
        # L25-27: slot "single-character" stale
        ("A **slot** is a single-character handle, usually a digit or a letter, that lets you refer to a utility by typing `tum flip 3` instead of its full name; tum hands them out automatically (`1`, `2`, `3`, …, then `a`, `b`, …) and you can pin one with `slot: 3` in the definition.",
         "A **tag** (also called a slot) lets you refer to a utility by typing `tum flip logs` instead of its full name. tum hands out single-character tags automatically (`1`, `2`, `3`, …, then `a`, `b`, …), but a tag can be any length — `--tag logs` at create time or `tum tag <ref> logs` at runtime sets a word-length tag. You can also pin one with `slot: logs` in the definition."),
    ]),
    ("README.md", [
        # L156: bad tum flip -P -p right example
        ("`tum flip -P -p right`",
         "`tum borrow -P -p right`"),
    ]),
]

for relpath, replacements in FIXES:
    path = os.path.join(ROOT, relpath)
    with open(path, encoding="utf-8") as f:
        content = f.read()
    changed = 0
    for old, in replacements:
        if old in content:
            content = content.replace(old, new, 1)
            changed += 1
        else:
            print(f"  NOT FOUND in {relpath}: {old[:70]}...")
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)
    print(f"  {relpath}: {changed}/{len(replacements)} replacements applied")
