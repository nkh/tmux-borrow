use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_resolve {
  my $tok = shift;
  return ("OK", $tok) if exists $CMD{$tok};   # exact match wins
  my @cand = sort grep { /^\Q$tok\E/ } keys %CMD;
  return ("NONE", undef) unless @cand;
  return ("OK", $cand[0]) if @cand == 1;
  return ("AMBIG", \@cand);
}
