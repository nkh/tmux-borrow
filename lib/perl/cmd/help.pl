use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_help {
  my $name = shift;
  if (!defined $name) { _tum_help_index(0); return; }
  my ($st,$resolved) = cmd_resolve($name);
  if    ($st eq "OK")    { _tum_help_cmd($resolved); }
  elsif ($st eq "AMBIG") { print STDERR "tum help: '$name' is ambiguous — ".join(" ", @$resolved)."\n"; exit 2; }
  else                   { print STDERR "tum help: unknown command '$name' (try 'tum --help')\n"; exit 2; }
}
