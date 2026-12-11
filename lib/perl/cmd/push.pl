use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_push {
  my $host = current_pane();
  my $pane;
  if (defined (my $op = _pane_override())) {   # FEAT-4: --pane <index> / --pane-id <id>
    $pane = $op;
  } else {
    $pane = _tum_target($host, "push: pick a pane");
    unless (defined $pane && length $pane) { exit 1; }   # nothing to push -> silent (rc 1)
  }
  ensure_session(hidden_session());
  my $seq = _push_next_seq();
  geom_capture($pane);
  tmut("move-pane","-s",$pane,"-t",hidden_session().":") or do { _tum_err("tum push: could not park $pane"); exit 1; };
  state_set($pane,"host","");
  state_set($pane,"push","$seq");
  _result($pane);
  exit 0;
}
