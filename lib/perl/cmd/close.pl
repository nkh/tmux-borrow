use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_close {
  my @argv = @_;
  local $PREVIEW = _pane_preview();   # PICK-3: pane picker preview (FZF_PREVIEW_*, ANSI-aware)
  my ($all,$orphans,$picker,$sess,@globs);
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("close"); }
    elsif ($a eq "--all"||$a eq "-a") { $all=1; }
    elsif ($a eq "--yes"||$a eq "-y") { $OPT{yes}=1; }
    elsif ($a eq "--orphans") { $orphans=1; }
    elsif ($a eq "--picker"||$a eq "--multi"||$a eq "-m") { $picker=1; }
    elsif ($a eq "--session") { $sess = shift @argv // die "tum close: --session needs a name\n"; _valid_or_die($sess, "session"); }
    else { push @globs, $a; }
  }
  $sess = $OPT{session} if !$sess && $OPT{session};
  if (defined $sess && $sess eq "toggle") { _tum_err("tum close: --session toggle is not allowed"); exit 2; }
  # C2: --pane <id> -> close the single explicit pane (no confirm, like globs)
  if ($OPT{pane} && length($OPT{pane})) {
    my $pane = $OPT{pane};
    $pane =~ /^%\d+$/ or do { _tum_err("tum close: --pane needs a pane id like %5"); exit 2; };
    tmux("kill-pane","-t",$pane);
    state_wipe($pane);
    _say("closed 1 pane\n");
    exit 0;
  }
  cleanup_toggle_sessions() if $orphans;
  if ($orphans) { _close_orphans(); return; }
  # globs (a name) come BEFORE the bare --all: `tum close foo --all` closes every
  # match of foo without a picker; `tum close foo` closes all matches too, but
  # shows a multi-select picker first when more than one matches.
  if (@globs || defined $sess) { _close_globs($sess, $all, @globs); return; }
  if ($all) { _close_all(); return; }
  if ($picker) { _close_multi(); return; }       # --multi/--picker -> multi-select kill
  _close_picker();   # bare -> single-select picker
}
