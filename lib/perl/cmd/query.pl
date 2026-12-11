use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_query {
  my @argv = @_;
  cleanup_toggle_sessions();
  my ($state_filter,$tag_filter,$layout_filter,$host_filter,$visible,$fmt,$fields,$print,$quiet);
  my $i = 0;
  while ($i < @argv) {
    my $a = $argv[$i];
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("query"); }
    elsif ($a eq "--state") { $i++; $state_filter = $argv[$i]; }
    elsif ($a eq "--tag") { $i++; $tag_filter = $argv[$i]; }
    elsif ($a eq "--layout") { $i++; $layout_filter = $argv[$i]; }
    elsif ($a eq "--host") { $i++; $host_filter = $argv[$i]; }
    elsif ($a eq "--visible-only") { $visible = 1; }
    elsif ($a eq "--fields") { $i++; $fields = $argv[$i]; }
    elsif ($a eq "--tsv") { $fmt = "tsv"; }
    elsif ($a eq "--json") { $fmt = "json"; }
    elsif ($a eq "--table") { $fmt = "table"; }
    elsif ($a eq "--print-pane-id") { $print = 1; }
    elsif ($a eq "--quiet") { $quiet = 1; }
    elsif ($a =~ /^-/) { _tum_err("tum query: unknown option: $a"); exit 2; }
    else { _tum_err("tum query: unexpected argument: $a (use a filter like --tag)"); exit 2; }
    $i++;
  }
  my $sess_filter = $OPT{session} // "";
  $fmt ||= (-t STDOUT) ? "table" : "tsv";
  my @COLS = qw(pane_id util layout host home type slot geom state session);
  my @FCOLS = @COLS;
  if (defined $fields && length $fields) {
    my %want = map { lc($_) => 1 } split /,/, $fields;
    my @f = grep { $want{$_} } @COLS;
    @FCOLS = @f if @f;
  }
  my %live = map { $_ => 1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my @rows;
  for my $p (scan_managed()) {
    my $id = $p->{pane}; my $utilv = $p->{util}; my $hostv = $p->{host} // "";
    my $homev = $p->{home} // ""; my $slotv = $p->{slot} // ""; my $geomv = $p->{geometry} // "";
    my $layv = $p->{layout} // ""; my $pushv = $p->{push} // "";
    my $sessv = $p->{session} // ""; $sessv = hidden_session() unless length $sessv;
    my $state = length($pushv) ? "pushed" : (!length($hostv) ? "hidden" : ($live{$hostv} ? "shown" : "orphan"));
    my $typev = length($homev) ? "owned" : "pool";
    next if defined $state_filter && length $state_filter && $state ne $state_filter;
    next if length $sess_filter && $sessv ne $sess_filter;
    next if defined $layout_filter && length $layout_filter && $layv ne $layout_filter;
    next if defined $host_filter && length $host_filter && $hostv ne $host_filter;
    next if $visible && $state ne "shown";
    if (defined $tag_filter && length $tag_filter) {
      my $tv = _util_tags($utilv) // "";
      my $m = 0; for my $t (split /,/, $tv) { ($t eq $tag_filter || index($t,$tag_filter)==0) and $m = 1; }
      next unless $m;
    }
    push @rows, { pane_id=>$id, util=>$utilv, layout=>$layv, host=>$hostv, home=>$homev, type=>$typev, slot=>$slotv, geom=>$geomv, state=>$state, session=>$sessv };
  }
  if ($print) { _core_emit(1, $quiet, map { $_->{pane_id} } @rows); exit 0; }
  exit 0 if $quiet;
  if ($fmt eq "json") {
    print "[" . join(",", map { my $r=$_; "{" . join(",", map { "\"$_\":\"".($r->{$_}//"")."\"" } @FCOLS) . "}" } @rows) . "]\n";
    exit 0;
  }
  my @proj = map { my $r=$_; [ map { (defined($r->{$_}) && length($r->{$_})) ? $r->{$_} : "-" } @FCOLS ] } @rows;
  if ($fmt eq "table") {
    # PARITY-FIX: bake each column's computed width into the format string
    # ("%-${w}s"), not "%-*s". The old `join("  ", map { "%-*s" } @FCOLS)`
    # produced a format needing 2N args (width,string pairs) but was fed only N
    # (the names / the values), so perl warned "Argument isn't numeric" and
    # "Missing argument" and printed a garbled table. With fixed widths the N
    # name args and N value args line up with the N conversions.
    my @w = map { length $_ } @FCOLS;
    for my $r (@proj) { for my $j (0..$#FCOLS) { $w[$j] = length($r->[$j]) if length($r->[$j]) > $w[$j]; } }
    my $fs = join("  ", map { "%-${_}s" } @w) . "\n";
    printf $fs, @FCOLS;
    for my $r (@proj) { printf $fs, @$r; }
  } else {
    print join("\t", @FCOLS)."\n";
    for my $r (@proj) { print join("\t", @$r)."\n"; }
  }
  exit 0;
}
