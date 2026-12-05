use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_pop {
  my $host = current_pane();
  if (defined (my $op = _pane_override())) {   # FEAT-4: --pane <index> / --pane-id <id>
    my $pv = state_getv($op, "push") // "";
    $pv =~ /^\d+$/ or do { _tum_err("tum pop: --pane $op is not on the push stack"); exit 1; };
    tmut("join-pane","-h","-s",$op,"-t",$host,"-d");
    state_set($op,"host",$host);
    state_set($op,"push","");
    geom_restore($op);
    _result($op);
    exit 0;
  }
  my ($best, $bestpane) = (0, "");
  for my $p (scan_managed()) {
    my $v = $p->{push};
    next unless defined $v && $v =~ /^\d+$/ && $v > $best;
    $best = $v; $bestpane = $p->{pane};
  }
  unless (length $bestpane) { exit 1; }   # nothing on the stack -> silent (rc 1)
  tmut("join-pane","-h","-s",$bestpane,"-t",$host,"-d");
  state_set($bestpane,"host",$host);
  state_set($bestpane,"push","");
  geom_restore($bestpane);
  _result($bestpane);
  exit 0;
}
