use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_remove {
  my ($type, @rest) = _parse_type_opt("remove", @_);
  my $name = $rest[0];
  (defined $name && length $name) or do { _tum_err("tum remove: usage: tum remove <name> [--type layout|util]"); exit 2; };
  my $dd = datadir();
  my @hits;
  push @hits, "$dd/layouts/$name.layout" if -f "$dd/layouts/$name.layout";
  push @hits, "$dd/utils/$name.util"     if -f "$dd/utils/$name.util";
  if (!@hits) { _tum_err("tum remove: no installed layout or util named '$name'"); exit 1; }
  if (@hits > 1) {
    (defined $type && length $type) or do { _tum_err("tum remove: '$name' is both a layout and a util; use --type layout|util"); exit 2; };
    @hits = ();
    push @hits, "$dd/layouts/$name.layout" if $type eq "layout" && -f "$dd/layouts/$name.layout";
    push @hits, "$dd/utils/$name.util"     if $type eq "util"    && -f "$dd/utils/$name.util";
    @hits or do { _tum_err("tum remove: no '$type' named '$name'"); exit 1; };
  }
  unlink $hits[0] or do { _tum_err("tum remove: failed to remove '$hits[0]'"); exit 1; };
  _result($hits[0]);
  print STDERR "removed: $hits[0]\n";
}
