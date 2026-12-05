use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_hide {
  my @argv = @_;
  my ($target,$lot,$print,$quiet,$json);
  my $i = 0;
  while ($i < @argv) {
    my $a = $argv[$i];
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("hide"); }
    elsif ($a eq "--lot"||$a eq "--to-lot") { $i++; $lot = $argv[$i]; }
    elsif ($a eq "--from") { $i++; $target = $argv[$i]; }
    elsif ($a eq "--from-tag"||$a eq "--tag") { $i++; $target = "tag:".$argv[$i]; }
    elsif ($a eq "--print-pane-id") { $print = 1; }
    elsif ($a eq "--json") { $json = 1; }
    elsif ($a eq "--quiet") { $quiet = 1; }
    elsif ($a eq "--keep"||$a eq "--no-focus") { }
    elsif ($a eq "-P"||$a eq "--picker") { $OPT{picker} = 1; }
    elsif ($a =~ /^-/) { _tum_err("tum hide: unknown option: $a"); exit 2; }
    else { $target = $a; }
    $i++;
  }
  local $OPT{json} = $json || $OPT{json};
  my $pane = _hide_resolve($target);
  my $hostv = state_getv($pane,"host") // "";
  if (!length $hostv) { _core_emit($print,$quiet,$pane); exit 0; }   # idempotent: already stashed
  if (defined $lot && length $lot) {
    ensure_session($lot) or do { _tum_err("tum hide: cannot create stash '$lot'"); exit 1; };
    state_set($pane,"session",$lot);
  } elsif (length $OPT{session}) {
    ensure_session($OPT{session}) or do { _tum_err("tum hide: cannot create stash '$OPT{session}'"); exit 1; };
    state_set($pane,"session",$OPT{session});
  }
  park($pane) or exit 1;
  _core_emit($print,$quiet,$pane); exit 0;
}
