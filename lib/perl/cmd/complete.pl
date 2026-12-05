use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_complete {
  my @argv = @_;
  my $host = current_pane();
  my @targets;
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("complete"); }
    elsif ($a eq "--session") { my $sv = shift @argv // do { _tum_err("tum complete: --session needs a name"); exit 2; }; _valid_or_die($sv, "session"); $OPT{session} = $sv; }
    elsif ($a eq "--position" || $a eq "--side") { @argv or do { _tum_err("tum complete: $a needs right|left|top|bottom"); exit 2; }; $OPT{position} = shift @argv; }
    elsif ($a eq "--picker") { }   # accepted (the popup is the default picker path); no-op here
    elsif ($a =~ /^-/) { _tum_err("tum complete: unknown option: $a"); exit 2; }
    else { push @targets, $a; }
  }
  if (length $OPT{session}) {
    ensure_session($OPT{session}) or do { _tum_err("tum complete: cannot create session $OPT{session}"); exit 1; };
    # complete is ensure-visible: a missing target is created BESIDE the host
    # (visible), never hidden in the lot. Clear the override so the cmd_borrow
    # call below does not route the create into the named lot.
    $OPT{session} = "";
  }
  for my $tok (@targets) {
    my $p = resolve_target($tok);
    if ($p) {
      if ($p->{host} eq "") { unpark($p->{pane},$host); }   # hidden -> show (ensure-visible)
      _result($p->{pane}); next;                        # shown -> no-op
    }
    my @h = grep { $_->{host} eq "" && (full_name($_) eq $tok || name_matches($tok, full_name($_))) } scan_managed();
    if (@h) { unpark($h[0]->{pane},$host); _result($h[0]->{pane}); next; }
    # missing -> create
    cmd_borrow($tok);
  }
}
