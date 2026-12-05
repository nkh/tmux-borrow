use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_list_installed {
  my ($type, @rest) = _parse_type_opt("list", @_);
  (@rest == 0) or do { _tum_err("tum list: unexpected argument: $rest[0]"); exit 2; };
  (!defined $type || !length $type || $type eq "layout" || $type eq "util") or do { _tum_err("tum list: --type must be layout or util"); exit 2; };
  my $dd = datadir();
  my @kinds;
  (!defined $type || $type eq "layout") && push @kinds, "layouts";
  (!defined $type || $type eq "util")    && push @kinds, "utils";
  my $found = 0;
  for my $k (@kinds) {
    for my $f (glob("$dd/$k/*.layout"), glob("$dd/$k/*.util")) {
      next unless -f $f;
      my $name = basename($f); $name =~ s/\.[^.]+$//;
      my $kind = $k; $kind =~ s/s$//;
      printf("%-16s %-6s %s\n", $name, $kind, _install_summary($f));
      $found = 1;
    }
  }
  $found or do { print STDERR "(no layouts or utils installed in $dd)\n"; exit 1; };
}
