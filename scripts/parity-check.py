#!/usr/bin/env python3
# scripts/parity-check.py — X-1: confirm the bash and perl versions accept the
# same flag set per command. Extracts the option flags from each cmd_<x> arg
# parse in bin/tum (bash) and bin/tum.pl (perl) and reports any bash↔perl diff.
# Exit 0 if the two versions agree on every command's flags; exit 1 otherwise.
#
# Run: python3 scripts/parity-check.py   (used by t/steps/112-parity.sh)
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def commands():
    # Since #51 the register loop lives in lib/core.sh; fall back to a monolithic
    # bin/tum for older checkouts.
    m = None
    for path in (f"{ROOT}/lib/core.sh", f"{ROOT}/bin/tum"):
        try:
            src = open(path).read()
        except FileNotFoundError:
            continue
        m = re.search(r'for _c in (.+?) do', src, re.S)
        if m:
            break
    if not m:
        return []
    toks = m.group(1).replace('\\', '').split()
    return [t.strip().rstrip(';') for t in toks if t.strip() and t.strip() != ';']

# commands whose perl sub is named differently than cmd_<cmd>
PERL_NAME = {'list': 'cmd_list_installed'}

def bash_flags(cmd):
    fn = f"cmd_{cmd.replace('-', '_')}"
    # Since #51 each cmd_<x> lives in lib/cmd/<x>.sh; fall back to a monolithic bin/tum.
    src = None; body = None
    for path in (f"{ROOT}/lib/cmd/{cmd.replace('-', '_')}.sh", f"{ROOT}/bin/tum"):
        try:
            s = open(path).read()
        except FileNotFoundError:
            continue
        m = re.search(rf'^{re.escape(fn)}\(\) .*?^}}', s, re.S | re.M)
        if m:
            src = s; body = m.group(0); break
    if body is None: return None
    flags = set()
    for line in body.splitlines():
        lm = re.match(r'\s*(-{1,2}[\w-]+(?:\|-{1,2}[\w-]+)*)\)', line)
        if lm:
            for f in lm.group(1).split('|'):
                flags.add(f.rstrip('=*'))
        em = re.match(r'\s*(-{1,2}[\w-]+)=\*\)', line)
        if em: flags.add(em.group(1))
    # if-check flags:  [[ "$x" == "--flag" ]]  (e.g. status --bar)
    for f in re.findall(r'==\s*"(-{1,2}[\w-]+)"', body):
        flags.add(f)
    # install/list/remove share the _parse_type_opt helper for --type
    if cmd in ('install', 'list', 'remove'):
        hm = re.search(r'^sub _parse_type_opt \{.*?^\}', src, re.S | re.M)
        if hm:
            for f in re.findall(r'eq "(-{1,2}[\w-]+)"', hm.group(0)):
                flags.add(f)
    return flags

def perl_flags(cmd):
    # Since the perl split, cmd_<x> lives in lib/perl/cmd/<x>.pl and shared
    # helpers (_parse_type_opt) in lib/perl/core.pl; fall back to a monolithic
    # bin/tum.pl for older checkouts. Read them all as one source blob.
    import glob
    src = ""
    for p in [f"{ROOT}/bin/tum.pl", f"{ROOT}/lib/perl/core.pl"] + sorted(glob.glob(f"{ROOT}/lib/perl/cmd/*.pl")):
        try:
            src += open(p).read() + "\n"
        except FileNotFoundError:
            pass
    sub = PERL_NAME.get(cmd, f"cmd_{cmd.replace('-','_')}")
    m = re.search(rf'^sub {re.escape(sub)} \{{.*?^\}}', src, re.S | re.M)
    if not m: return None
    body = m.group(0)
    flags = set()
    for f in re.findall(r'eq "(-{1,2}[\w-]+)"', body):
        flags.add(f)
    for f in re.findall(r'=~ /^(-{1,2}[\w-]+)=/', body):
        flags.add(f)
    # install/list/remove share the _parse_type_opt helper for --type
    if cmd in ('install', 'list', 'remove'):
        hm = re.search(r'^sub _parse_type_opt \{.*?^\}', src, re.S | re.M)
        if hm:
            for f in re.findall(r'eq "(-{1,2}[\w-]+)"', hm.group(0)):
                flags.add(f)
    return flags

# -h/--help are handled at the dispatcher level in both versions (and via the
# shared manpage); exclude them from the diff (not a per-cmd parity signal).
EXCLUDE = {'-h', '--help'}

def main():
    drift = 0
    for c in commands():
        bf = bash_flags(c)
        pf = perl_flags(c)
        if bf is None:
            print(f"{c}: no bash cmd_{c.replace('-','_')}"); drift += 1; continue
        if pf is None:
            print(f"{c}: no perl {PERL_NAME.get(c, 'cmd_'+c.replace('-','_'))}"); drift += 1; continue
        bf -= EXCLUDE; pf -= EXCLUDE
        only_bash = sorted(bf - pf); only_perl = sorted(pf - bf)
        if only_bash or only_perl:
            drift += 1
            parts = []
            if only_bash: parts.append(f"only-bash:{only_bash}")
            if only_perl: parts.append(f"only-perl:{only_perl}")
            print(f"{c}: {'; '.join(parts)}")
    if drift:
        print(f"\n{drift} command(s) with bash↔perl flag drift")
        sys.exit(1)
    print(f"OK: bash and perl agree on flags for all {len(commands())} commands")
    sys.exit(0)

if __name__ == '__main__':
    main()
