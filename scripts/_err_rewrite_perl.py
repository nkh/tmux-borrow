#!/usr/bin/env python3
"""One-off: replace `print STDERR "msg\\n"; exit N` (N!=0) error sites in
bin/tum.pl with `_tum_err("msg"); exit N`, so perl errors are silent by default
(--verbose/-v or --popup surfaces them, parity with bash). die-based errors are
already routed through _tum_err via the dispatcher's eval. The trailing \\n is
dropped ( _tum_err adds its own)."""
import re, sys

p = sys.argv[1]
src = open(p).read()

# Match:  print STDERR "msg\n"; exit N     (N = 1, 2, $?, … but NOT 0)
pat = re.compile(r'print STDERR "([^"]*)\\n"; exit (\S+)')
def repl(m):
    msg, val = m.group(1), m.group(2)
    if val.strip() == "0":
        return m.group(0)            # success exit — not an error, leave it
    return f'_tum_err("{msg}"); exit {val}'

new, n = pat.subn(repl, src)
open(p, 'w').write(new)
print(f"{p}: replaced {n} print-STDERR-exit error sites with _tum_err")
