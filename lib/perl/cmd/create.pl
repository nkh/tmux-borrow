use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_create {
  my @argv = @_;
  my ($name,$adhoc,$owned,$park_lot,$bg,$to,$to_set,$size,$focus,$opt_name);
  my ($print,$quiet,$json) = (0,0,0);
  my ($tag,@sets,@run);
  my $i = 0;
  while ($i < @argv) {
    my $a = $argv[$i];
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("create"); }
    elsif ($a eq "--owned") { $owned = 1; }
    elsif ($a eq "--pool") { $owned = 0; }
    elsif ($a eq "--new") { }
    elsif ($a eq "--park") { $i++; $park_lot = $argv[$i]; }
    elsif ($a eq "--bg"||$a eq "--background"||$a eq "--hidden") { $bg = 1; }
    elsif ($a eq "--to") { $i++; $to = $argv[$i]; $to_set = 1; }
    elsif ($a eq "--to-current") { $to = ""; $to_set = 1; }
    elsif ($a eq "--side"||$a eq "--position") { $i++; $OPT{position} = $argv[$i]; }
    elsif ($a eq "--size") { $i++; $size = $argv[$i]; }
    elsif ($a eq "--focus") { $focus = 1; }
    elsif ($a eq "--no-focus") { $focus = 0; }
    elsif ($a eq "--name") { $i++; $opt_name = $argv[$i]; }
    elsif ($a eq "--util") { $i++; $name = $argv[$i]; }
    elsif ($a eq "-t"||$a eq "--tag"||$a eq "--slot") { $i++; $tag = $argv[$i]; }
    elsif ($a eq "-s"||$a eq "--set") { $i++; push @sets, $argv[$i]; }
    elsif ($a eq "-f"||$a eq "--profile") { $i++; $OPT{deffile} = $argv[$i]; }
    elsif ($a eq "--check-size") { $OPT{check_size} = 1; }
    elsif ($a eq "--check-minimum-size") { $OPT{check_min} = 1; }
    elsif ($a eq "--print-pane-id") { $print = 1; }
    elsif ($a eq "--json") { $json = 1; }
    elsif ($a eq "--quiet") { $quiet = 1; }
    elsif ($a eq "-P"||$a eq "--picker") { $OPT{picker} = 1; }
    elsif ($a eq "--"||$a eq "--run") { $adhoc = 1; $i++; @run = @argv[$i..$#argv]; last; }
    elsif ($a =~ /^-/) { _tum_err("tum create: unknown option: $a"); exit 2; }
    else { $name //= $a; }
    $i++;
  }
  _valid_or_die($tag, "slot (--tag)") if defined $tag;
  if (defined $tag && length $tag && _slot_is_taken($tag)) { print STDERR "tum create: --tag '$tag' is already in use by another utility\n"; exit 1; }
  for my $s (@sets) { die "tum create: --set needs key=value: $s\n" unless $s =~ /=/; _valid_or_die(substr($s,index($s,"=")+1), "set value"); }
  local $OPT{json} = $json || $OPT{json};
  my $host = $to_set ? $to : current_pane();
  $host = current_pane() if !defined $host || !length $host;
  length $host or do { _tum_err("tum create: no host pane (use --to <pane-id>)"); exit 1; };
  local $ENV{TUM_TARGET_PANE} = $host if $to_set;   # so any internal current_pane() returns the target host
  my $home = $owned ? $host : "";
  if (defined $park_lot && length $park_lot) {
    ensure_session($park_lot) or do { _tum_err("tum create: cannot create stash '$park_lot'"); exit 1; };
    $OPT{pool_session} = $park_lot; $OPT{bg} = 1;
  } elsif ($bg) {
    $OPT{bg} = 1;
  } elsif (length $OPT{session}) {
    ensure_session($OPT{session}) or do { _tum_err("tum create: cannot create stash '$OPT{session}'"); exit 1; };
    $OPT{pool_session} = $OPT{session}; $OPT{bg} = 1;
  }
  my $pane;
  if ($adhoc) {
    @run or do { _tum_err("tum create: -- needs a command"); exit 2; };
    my $an = $opt_name // $name // basename($run[0]) // "adhoc";
    _valid_or_die($an, "adhoc name");
    my $aslot = _slot_for($host, $tag);
    $pane = adhoc_create($host,$home,$an,$aslot,@run);
  } else {
    unless (defined $name && length $name) {
      my @defs; for my $d (defs_dirs()) { push @defs, bsd_glob("$d/*.util"); }
      my @names = map { my $n = basename($_); $n =~ s/\.(util|layout)$//; $n } @defs;
      $name = tpick("create: pick a utility or layout", @names) or exit 1;
    }
    -f $name or _valid_or_die($name, "utility name");
    my $def = $OPT{deffile} // defs_path($name);
    if (defined $def && $def =~ /\.layout\z/) {
      (defined $OPT{position} || defined $size) and do { _tum_err("tum create: --side/--size apply to utilities, not layouts"); exit 2; };
      my $gslot = borrow_layout($name,$host,$home,$tag);
      _core_emit($print,$quiet,$gslot); exit 0;
    }
    $pane = borrow_create($name,$host,$home,$tag,\@sets);
  }
  _apply_size($pane,$size) if defined $size && length $size;
  tmux("select-pane","-t",$pane) if $focus;
  _core_emit($print,$quiet,$pane); exit 0;
}
