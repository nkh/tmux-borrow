use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_position {
  my @argv = @_;
  local $PREVIEW = _pane_preview();   # PICK-3: pane picker preview (FZF_PREVIEW_*, ANSI-aware)
  my $side = shift @argv // "";
  unless ($side =~ /^(right|left|top|bottom)$/) { _tum_err("tum position: usage: tum position <right|left|top|bottom> [target...]"); exit 2; }
  my $host = current_pane();
  my $rc = 0;
  if (defined (my $op = _pane_override())) {   # FEAT-4: --pane <index> / --pane-id <id>
    my $h = state_getv($op,"host"); $h = $host unless length $h;
    _reposition($op,$h,$side) or $rc=1;
    print "$op\n"; exit $rc;
  }
  if (!@argv) {
    # no target -> the focused/shown utility (tum_target); reposition beside ITS host
    my $focused = _tum_target($host, "position: pick a pane");
    unless (defined $focused && length $focused) { _tum_err("tum position: nothing shown to reposition here"); exit 1; }
    my $h = state_getv($focused,"host"); $h = $host unless length $h;
    _reposition($focused,$h,$side) or $rc=1;
    print "$focused\n"; exit $rc;
  }
  for my $t (@argv) {
    my $p = resolve_target($t);
    unless ($p) { print STDERR "tum position: '$t' is not shown here\n"; $rc=1; next; }
    my $h = state_getv($p->{pane},"host"); $h = $host unless length $h;
    _reposition($p->{pane},$h,$side) or $rc=1;
    print(($p->{pane})."\n");
  }
  exit $rc;
}
