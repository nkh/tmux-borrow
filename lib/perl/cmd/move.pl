use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_move {
  my @argv = @_;
  my ($from,$from_tag,$to,$to_lot,$to_window,$purge,$consume,$side,$size,$focus,$exact);
  my ($to_set,$lot_set,$win_set,$print,$quiet,$json) = (0,0,0,0,0,0);
  my $i = 0;
  while ($i < @argv) {
    my $a = $argv[$i];
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("move"); }
    elsif ($a eq "--from") { $i++; $from = $argv[$i]; }
    elsif ($a eq "--from-tag" || $a eq "--from-slot") { $i++; $from_tag = $argv[$i]; }
    elsif ($a eq "--from-current") { $from = undef; $from_tag = undef; }
    elsif ($a eq "--to") { $i++; $to = $argv[$i]; $to_set = 1; }
    elsif ($a eq "--to-current") { $to = ""; $to_set = 1; }
    elsif ($a eq "--to-lot" || $a eq "--lot") { $i++; $to_lot = $argv[$i]; $lot_set = 1; }
    elsif ($a eq "--to-window") { $i++; $to_window = $argv[$i]; $win_set = 1; }
    elsif ($a eq "--side" || $a eq "--position") { $i++; $side = $argv[$i]; }
    elsif ($a eq "--size") { $i++; $size = $argv[$i]; }
    elsif ($a eq "--keep") { $consume = 0; }
    elsif ($a eq "--consume") { $consume = 1; }
    elsif ($a eq "--purge") { $purge = 1; }
    elsif ($a eq "--capture-geometry") { }
    elsif ($a eq "--focus") { $focus = 1; }
    elsif ($a eq "--no-focus") { $focus = 0; }
    elsif ($a eq "--exact") { $exact = 1; }
    elsif ($a eq "--print-pane-id") { $print = 1; }
    elsif ($a eq "--json") { $json = 1; }
    elsif ($a eq "--quiet") { $quiet = 1; }
    elsif ($a eq "-P" || $a eq "--picker") { $OPT{picker} = 1; }
    elsif ($a =~ /^-/) { _tum_err("tum move: unknown option: $a"); exit 2; }
    else { $from //= $a; }
    $i++;
  }
  local $OPT{json} = $json || $OPT{json};
  my $pane = _move_source($from,$from_tag,$exact);
  if ($purge) { tmux("kill-pane","-t",$pane); _core_emit($print,$quiet,$pane); exit 0; }
  if ($win_set) {
    tmut("break-pane","-t",$pane,"-s",$to_window) or do { _tum_err("tum move: could not break pane $pane to $to_window"); exit 1; };
    state_wipe($pane) if $consume;
    _core_emit($print,$quiet,$pane); exit 0;
  }
  if ($lot_set) {
    ensure_session($to_lot) or do { _tum_err("tum move: cannot create stash '$to_lot'"); exit 1; };
    state_set($pane,"session",$to_lot);
    park($pane) or exit 1;
    _core_emit($print,$quiet,$pane); exit 0;
  }
  if ($to_set) {
    my $host = length $to ? $to : current_pane();
    state_set($pane,"position",$side) if defined $side && length $side;
    unpark($pane,$host) or do { _tum_err("tum move: could not move $pane beside $host"); exit 1; };
    _apply_size($pane,$size) if defined $size && length $size;
    tmux("select-pane","-t",$pane) if $focus;
    _core_emit($print,$quiet,$pane); exit 0;
  }
  if (length $OPT{session}) {
    ensure_session($OPT{session}) or do { _tum_err("tum move: cannot create stash '$OPT{session}'"); exit 1; };
    state_set($pane,"session",$OPT{session});
    park($pane) or exit 1;
    _core_emit($print,$quiet,$pane); exit 0;
  }
  _tum_err("tum move: needs a destination (--to <host>, --to-lot <stash>, --to-window <win>, or --purge)");
  exit 2;
}
