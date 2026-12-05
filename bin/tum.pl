#!/usr/bin/env perl
# bin/tum.pl — thin dispatcher. Shared substrate in lib/perl/core.pl;
# each command in lib/perl/cmd/<name>.pl. Mirrors bash (bin/tum +
# lib/core.sh + lib/cmd/*.sh). Loads them, registers commands, runs main().
use strict;
use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
use FindBin;
use lib "$FindBin::RealBin/../lib/perl";
require "core.pl";
require "cmd/adopt.pl";
require "cmd/bindings.pl";
require "cmd/borrow.pl";
require "cmd/break.pl";
require "cmd/check.pl";
require "cmd/close.pl";
require "cmd/complete.pl";
require "cmd/config.pl";
require "cmd/create.pl";
require "cmd/flip.pl";
require "cmd/help.pl";
require "cmd/hide.pl";
require "cmd/install.pl";
require "cmd/list.pl";
require "cmd/list_installed.pl";
require "cmd/ls.pl";
require "cmd/move.pl";
require "cmd/pop.pl";
require "cmd/position.pl";
require "cmd/push.pl";
require "cmd/query.pl";
require "cmd/register.pl";
require "cmd/remove.pl";
require "cmd/resolve.pl";
require "cmd/restore.pl";
require "cmd/save.pl";
require "cmd/select.pl";
require "cmd/status.pl";
require "cmd/swap.pl";
require "cmd/tag.pl";
require "cmd/toggle.pl";
# ─── dispatch ───────────────────────────────────────────────────────────────
cmd_register($_, \&{"cmd_$_"}) for qw(adopt bindings borrow break check close
  complete config create flip hide install ls move pop position push query remove
  restore save select status swap tag toggle);
# FEAT-3: the perl internal helper cmd_list (registered command names) already
# exists, so the FEAT-3 "list" command is cmd_list_installed; register it
# explicitly. install/remove use cmd_install/cmd_remove (in the qw above).
cmd_register("list", \&cmd_list_installed);
# Parity: the exit policy (@tum-exit), layout reuse=/command= attrs, full
# cmd_cleanup, flip/toggle/push/pop/adopt/position/break, input/env/argv,
# ls color, status glyphs, save JSON, bindings, and the V2 save --window/restore
# (native _tree_* subs, #51) are all ported. Run `make test-both` to verify.


main();
exit 0;
