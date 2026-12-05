#!/usr/bin/env python3
"""One-off: replace `echo "msg" >&2; return N`/`exit N` (N!=0) error sites in
bin/tum with `_tum_err "msg"; return/exit N`, so errors are silent by default
(--verbose/-v or --popup surfaces them). Info echoes (no return/exit) are left
alone. Same-line patterns only; multi-line error paths are reviewed manually."""
import re, sys

p = sys.argv[1]
src = open(p).read()

# Match:  echo "<msg>" >&2;  return N   (N = 1, 2, $?, $rc, … but NOT 0)
#         echo "<msg>" >&2;  exit N
# Also  `>&2; return` / `>&2; exit` (bare) — usually an error path.
# The message is a double-quoted string (no escaped quotes inside — true for
# every tum error message).
pat = re.compile(
    r'echo ("[^"]*") >&2; (return|exit)(?: ([^;}]+))?'
)
def repl(m):
    msg, kw, val = m.group(1), m.group(2), m.group(3)
    if val is not None and val.strip() == "0":
        return m.group(0)            # success return — not an error, leave it
    tail = f" {val}" if val is not None else ""
    return f'_tum_err {msg}; {kw}{tail}'

new, n = pat.subn(repl, src)
open(p, 'w').write(new)
print(f"{p}: replaced {n} error echoes with _tum_err")
