use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_restore {
  my @argv = @_;
  my ($file, $session);
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("restore"); }
    elsif ($a eq "--session") { $session = shift @argv // die "tum restore: --session needs a name\n"; }
    else { $file //= $a; }
  }
  die "tum restore: needs a window-snapshot JSON file (from `tum save --window`)\n" unless defined $file && length $file;
  die "tum restore: no such file: $file\n" unless -f $file;
  # Native perl tree engine (#51) — no python tum-tree.py in the runtime path.
  _tree_replay($file, $session);
}
