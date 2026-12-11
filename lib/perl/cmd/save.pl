use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_save {
  my @argv = @_;
  my ($json,$outfile,$winmode,$win);
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("save"); }
    elsif ($a eq "-j" || $a eq "--json") { $json=1; }
    elsif ($a eq "--window") { $winmode=1; if (@argv && $argv[0] !~ /^-/) { $win = shift @argv; } }
    elsif ($a eq "-o") { $outfile = shift @argv // die "tum save: -o needs a path\n"; }
    else { _tum_err("tum save: unknown option: $a"); exit 2; }
  }
  if ($winmode) {
    # --window: snapshot the current window's pane tree (restorable by `tum restore`).
    my $host = current_pane();
    my $w = $win // tmux("display-message","-p","-t",$host,"#{window_id}");
    # Native perl tree engine (#51) — no python tum-tree.py in the runtime path.
    my $jsonout = _tree_reconstruct($w);
    die "tum save: --window reconstruction failed\n" unless defined $jsonout && length $jsonout;
    if (defined $outfile) {
      open(my $of, ">", $outfile) or die "tum save: cannot write $outfile: $!\n";
      print $of $jsonout; close $of;
      print STDERR "saved window $w -> $outfile\n" if _verbose();
    } else {
      print $jsonout;
    }
    return;
  }
  my @rows = scan_managed();
  my @recs;
  for my $p (@rows) {
    my $sess = $p->{session} || hidden_session();
    (my $ns = $p->{layout} // "") =~ s/:.*//;
    my $cmd = tmux("display-message","-p","-t",$p->{pane},"#{pane_current_command}");
    my %r = ( session=>$sess, pane=>$p->{pane}, util=>$p->{util}, namespace=>$ns,
              command=>$cmd, visible=>($p->{host} ne "" ? 1 : 0), host=>$p->{host},
              slot=>$p->{slot}, geometry=>$p->{geometry}, src=>$p->{src} );
    push @recs, \%r;
  }
  my $out;
  if ($json) {
    # compact JSON array (no spaces, visible as a bare bool) — matches bash
    # cmd_save so consumers/tests can substring-match `"util":"top"` etc.
    $out = "[";
    my $first = 1;
    for my $r (@recs) {
      $out .= "," unless $first; $first = 0;
      $out .= sprintf '{"session":%s,"pane":%s,"util":%s,"namespace":%s,"command":%s,"visible":%s,"host":%s,"slot":%s,"geometry":%s,"src":%s}',
        _json_str($r->{session}), _json_str($r->{pane}), _json_str($r->{util}),
        _json_str($r->{namespace}), _json_str($r->{command}),
        ($r->{visible} ? "true" : "false"),
        _json_str($r->{host}), _json_str($r->{slot}),
        _json_str($r->{geometry}), _json_str($r->{src});
    }
    $out .= "]\n";
  } else {
    my %by_sess; push @{$by_sess{$_->{session}}}, $_ for @recs;
    for my $s (sort keys %by_sess) {
      $out .= "\n# session: $s\n";
      for my $r (@{$by_sess{$s}}) {
        $out .= "# pane=$r->{pane} host=$r->{host} slot=$r->{slot} src=$r->{src} visible=".($r->{visible}?"yes":"no")." command=$r->{command}\n";
        my $anc = $r->{host} || "(hidden)";
        $out .= "$r->{util}: anchor=$anc, side=right, size=".($r->{geometry}||"-")."\n";
      }
    }
  }
  if (defined $outfile) { open(my $fh,">",$outfile) or die "tum save: cannot write $outfile: $!\n"; print $fh $out; close $fh; }
  else { print $out; }
}
