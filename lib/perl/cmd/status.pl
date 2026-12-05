use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_status {
  my @argv = @_;
  if (@argv && $argv[0] eq "--bar") {    # aggregate bar: <glyph> <live>/<orphan>/<detached>
    my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
    my ($live,$orph,$det) = (0,0,0);
    for my $p (scan_managed()) {
      if    ($p->{push} ne "")                  { $det++; }
      elsif ($p->{host} eq "")                  { $det++; }
      elsif ($live{$p->{host}})                 { $live++; }
      else                                      { $orph++; }
    }
    my $g = _glyph("\@tum-borrowed-glyph", "§");
    print "$g $live/$orph/$det\n";
    return;
  }
  my $pane = $argv[0] // current_pane();
  my $borrowed_g = _glyph("\@tum-borrowed-glyph", "§");
  my $host_g = _glyph("\@tum-host-glyph", "÷");
  my ($uv,$us) = state_get($pane,"util");
  if ($us eq "set") {
    # managed pane: "!<glyph> <util>" — leading '!' if shown but its host is dead
    my $hostv = state_getv($pane,"host");
    my $prefix = "";
    if (length $hostv) {
      my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
      $prefix = "!" unless $live{$hostv};
    }
    print "$prefix$borrowed_g $uv\n";
    return;
  }
  # host pane: emit the host glyph only if a HIDDEN utility is parked FOR this
  # host specifically (A1: @tum-parkhost records who parked it, so a different
  # host that never touched the utility shows no spurious glyph — even though a
  # pool utility is theoretically reusable by any host).
  my $has_parked = 0;
  for my $p (scan_managed()) {
    next unless $p->{host} eq "" && $p->{push} eq "";
    next if _tum_is_toggle_pane($p->{pane});
    my $ph = state_getv($p->{pane}, "parkhost") // "";
    if ($ph eq $pane) { $has_parked = 1; last; }
  }
  print(($has_parked ? $host_g : ""), "\n");
}
