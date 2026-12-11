use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_break {
  my $host = current_pane();
  my $pane;
  if ($OPT{pane} && length($OPT{pane})) {            # C2: --pane <id>
    $pane = $OPT{pane};
    $pane =~ /^%\d+$/ or do { _tum_err("tum break: --pane needs a pane id like %5"); exit 2; };
  } else {
    $pane = _tum_target($host, "break: pick a pane");
    unless (defined $pane && length $pane) { exit 1; }   # nothing to break -> silent (rc 1)
  }
  my $sess = state_getv($pane,"session");
  if (defined $sess && $sess =~ /^tum-toggle-/) {
    state_set($pane,"session",hidden_session());   # toggle utility -> default lot
    _result($pane); exit 0;
  }
  my $win = tmux("break-pane","-s",$pane,"-P","-F","#{window_id}");
  unless ($? == 0 && length $win) { _tum_err("tum break: break-pane failed"); exit 1; }
  state_wipe($pane);
  print "$win\n";
  exit 0;
}
