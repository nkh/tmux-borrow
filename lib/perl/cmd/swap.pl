use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_swap {
  my @argv = @_;
  local $PREVIEW = _pane_preview();   # PICK-3: pane picker preview (FZF_PREVIEW_*, ANSI-aware)
  my @args;
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("swap"); }
    elsif ($a eq "--picker" || $a eq "-P") { }   # accepted; picker used when several hidden match
    else { push @args, $a; }
  }
  die "tum swap: too many arguments (usage: tum swap [[out] in])\n" if @args > 2;
  # 0-arg: outgoing = focused, incoming = pick from every hidden pane.
  # 1-arg: outgoing = focused, incoming = that name/slot.
  # 2-arg: outgoing = <args[0]> (a shown managed pane), incoming = <args[1]>.
  my $focused = current_pane();
  my ($outgoing, $want);
  if (@args == 2) {
    $outgoing = _resolve_shown($args[0]);
    die "tum swap: no shown managed pane '$args[0]' to swap out\n" unless defined $outgoing;
    $want = $args[1];
  } else {
    $outgoing = $focused;
    $want = @args ? $args[0] : "";   # empty for 0-arg -> swap_target matches every hidden pane
  }
  my ($uv,$us) = state_get($outgoing, "util");
  unless ($us eq "set") { _tum_err("tum swap: the outgoing pane is not a borrowed utility; nothing to swap out (try 'tum flip $want')"); exit 1; }
  my $host = state_getv($outgoing, "host");
  unless ($host) { _tum_err("tum swap: outgoing pane has no host to rejoin"); exit 1; }
  my $incoming = swap_target($want, $host);
  unless (defined $incoming) { _tum_err("tum swap: no hidden '$want' to bring in"); exit 1; }
  my $geom = state_getv($outgoing, "geometry");
  my $side = state_getv($outgoing, "position") || "right";
  my $wdims = state_getv($outgoing, "windims");
  park($outgoing) or do { _tum_err("tum swap: could not park the outgoing pane"); exit 1; };
  # the geometry rides the join itself: stamp the outgoing's place on the
  # incoming BEFORE the unpark so the sized join carries it (no 50/50 flash,
  # no post-hoc resize; clamps come from unpark's region/floor guards).
  state_set($incoming, "position", $side);
  if (defined $geom && length $geom) { state_set($incoming, "geometry", $geom); }
  if (defined $wdims && length $wdims) { state_set($incoming, "windims", $wdims); }
  unless (unpark($incoming, $host)) {
    print STDERR "tum swap: could not bring '$want' in; rolling back\n";
    state_set($outgoing, "position", $side);
    unpark($outgoing, $host);
    park($incoming);
    exit 1;
  }
  _result($incoming);
  exit 0;
}
