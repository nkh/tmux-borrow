#!/usr/bin/env python3
r"""B7: replace literal en-dash (U+2013) with ASCII hyphen in man/*.md sources.

The en-dashes are in slot-range notation inside code spans (`` `0–9` `` → `` `0-9` ``).
They render as \[en] in roff, which looks like a wide dash — wrong for a character
range you'd type. Em-dashes (U+2014, —) in prose are correct man-page typography
(\[em]) and are left untouched.

The Makefile's `-f markdown-smart` already prevents pandoc from *converting*
hyphens to en-dashes; this script fixes characters already baked into the sources.
"""
import glob

ENDASH = "\u2013"  # –
HYPHEN = "-"

changed = []
for f in sorted(glob.glob("man/*.md")):
    with open(f, encoding="utf-8") as fh:
        src = fh.read()
    if ENDASH not in src:
        continue
    n = src.count(ENDASH)
    fixed = src.replace(ENDASH, HYPHEN)
    with open(f, "w", encoding="utf-8") as fh:
        fh.write(fixed)
    changed.append((f, n))

for f, n in changed:
    print(f"  fixed {n} en-dash(es) in {f}")
print(f"total: {len(changed)} files, {sum(n for _, n in changed)} replacements")
