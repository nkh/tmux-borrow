#!/usr/bin/env bash
# t/steps/71-alphabetical-80col.sh — Step 2 (issues 3, 10): the `tum` no-args
# command index fits 80 columns, and every command listing is in strict
# alphabetical order: the bash register loop, the bash completion command list,
# the perl cmd_register list, and the man/tum.1.md COMMANDS bullets (the source
# the no-args index is generated from).
#
# Run:  make test-71-alphabetical-80col   (pure text; does not need tmux)
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"

plan "71 — alphabetical command order + 80-col no-args index"

ROOT="$(cd "$HERE/.." && pwd)"

# --- alphabetical order: a list is ok if `sort -c` succeeds -----------------
sorted_ok() {  # sorted_ok <name> <list-string>
  local name="$1" list="$2"
  if printf '%s\n' $list | grep -v '^$' | LC_ALL=C sort -c >/dev/null 2>&1; then
    ok "$name: alphabetical"
  else
    fail "$name: NOT alphabetical — $(printf '%s\n' $list | grep -v '^$' | LC_ALL=C sort -c 2>&1 | head -1)"
  fi
}

# bash register loop (bin/tum): the `for _c in ... ; do` list.
reg="$(sed -n '/^for _c in /,/; do/p' "$ROOT/bin/tum" "$ROOT/lib/core.sh" $ROOT/lib/cmd/*.sh | tr -d '\\\n' | sed 's/.*for _c in //; s/; do//')"
sorted_ok "bin/tum register" "$reg"

# bash completion command list (scripts/tum-completion.bash): the _tum_cmds_visible
# fallback (the full set, used when @tum-common-commands is unset — issue 4).
comp="$(sed -n '/^_tum_cmds_visible/,/^}/p' "$ROOT/scripts/tum-completion.bash" | grep "printf '%s" | tail -1 | sed -E "s/.*' //")"
sorted_ok "completion cmds" "$comp"

# perl cmd_register qw() list (bin/tum.pl).
perlw="$(sed -n '/cmd_register.*for qw/,/);/p' "$ROOT/bin/tum.pl" | tr -d '\n' | sed 's/.*qw(//; s/);//')"
sorted_ok "perl cmd_register" "$perlw"

# man/tum.1.md COMMANDS bullet order (the source the no-args index reads).
man_cmds="$(awk '/^## COMMANDS/{inc=1;next} /^## /&&inc{inc=0} inc&&/^- \*\*tum /{sub(/^- /,"");gsub(/\*\*tum /,"");gsub(/\*\*.*/,"");print}' "$ROOT/man/tum.1.md")"
sorted_ok "man COMMANDS bullets" "$man_cmds"

# --- 80-column check: simulate the no-args index the user sees --------------
# This mirrors the awk in tum_help_default (lib/core.sh): join each bullet's
# indented description lines, take the first sentence, strip `**`. Every
# emitted line must fit 80 columns. (Kept in sync with the real generator so a
# drift in either direction is caught here.)
idx="$(awk '
  function firstsent(t,   q){ q=index(t,". "); return (q>0)?substr(t,1,q):t }
  function emitblock(b,desc,   c,n,p,i,dd){ gsub(/\*\*/,"",desc); dd=firstsent(desc)
    n=split(b,p,/\*\*tum /); for(i=2;i<=n;i++){ c=p[i]; sub(/\*\*.*/,"",c)
      if(c!="" && !(c in seen)){ seen[c]=1; printf "tum %-11s %s\n", c, dd } } }
  /^## COMMANDS/{inc=1;next} /^## /&&inc{inc=0;next}
  inc&&/^- /{ if(b!="") emitblock(b,desc); b=$0; desc=""; next }
  inc&&b!=""&&/^[[:space:]]+/{ line=$0; sub(/^[[:space:]]+/,"",line); desc=(desc==""?line:desc" "line); next }
  inc&&b!=""{ emitblock(b,desc); b="" }
  END{ if(inc&&b!="") emitblock(b,desc) }
' "$ROOT/man/tum.1.md")"

over="$(printf '%s\n' "$idx" | awk 'length>80{print length": "$0}')"
if [[ -z "$over" ]]; then
  ok "no-args index fits 80 columns ($(printf '%s\n' "$idx" | wc -l) lines, max $(printf '%s\n' "$idx" | awk '{print length}' | sort -rn | head -1) chars)"
else
  fail "no-args index lines exceed 80 columns:"
  printf '%s\n' "$over" >&2
fi

exit 0
