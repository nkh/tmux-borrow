use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_adopt {
  my @argv = @_;
  my ($name, $others, $hide, $outfile);
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("adopt"); }
    elsif ($a eq "--window" || $a eq "--others") { $others = 1; }   # C4: --others is the new name; --window alias
    elsif ($a eq "--hide") { $hide = 1; }                            # C4: park adopted pane(s) hidden
    elsif ($a eq "-o" || $a eq "--output") {
      $outfile = shift @argv;
      (defined $outfile && length $outfile) or do { _tum_err("tum adopt: -o needs a path"); exit 2; };
    }
    elsif ($a =~ /^-/) { _tum_err("tum adopt: unknown option: $a"); exit 2; }
    else {
      !defined $name ? ($name = $a) : do { _tum_err("tum adopt: unexpected extra argument: $a"); exit 2; };
    }
  }
  if ($others && length($OPT{pane} // "")) { _tum_err("tum adopt: --pane and --others are mutually exclusive"); exit 2; }
  if ($others) { _adopt_window($hide, $OPT{session} // ""); return; }
  # -o/--output: write the .util to <path>; derive name from basename if none given.
  if (defined $outfile && length $outfile && !(defined $name && length $name)) {
    ($name = $outfile) =~ s#.*/##; $name =~ s/\.util$//;
    length $name or do { _tum_err("tum adopt: -o path has no usable name"); exit 2; };
  }
  $name //= "";
  # FEAT-4: --pane <index> / --pane-id <id> (resolved to an id by the dispatcher)
  # adopts that specific pane instead of the focused one. adopt targets an
  # UNMANAGED pane, so it does its own exists / not-managed check here.
  my $host;
  if (length($OPT{pane} // "")) {
    $host = $OPT{pane};
    length(tmux("display-message","-p","-t",$host,"#{pane_id}")) or do { _tum_err("tum adopt: pane $host does not exist"); exit 2; };
    (state_get($host,"util"))[1] eq "set" and do { _tum_err("tum adopt: pane $host is already managed"); exit 1; };
  } else {
    $host = current_pane();
  }
  my ($uv,$us) = state_get($host,"util");
  if ($us eq "set") { _tum_err("tum adopt: $host is already managed ($uv)"); exit 1; }
  if ($name eq "") {
    # anon: mark the current pane a temporary utility (util=adopt-<pane>, src=adopted-anon)
    if (defined $outfile && length $outfile) { _tum_err("tum adopt: -o/--output requires a named adopt (anon writes no .util)"); exit 2; }
    _init_state($host, "adopt-$host", $host, "", "", "adopted-anon", "close");
  }
  else {
  # named: capture command/args/cwd from /proc/$pid and write <name>.util (or -o path)
  my $pid = tmux("display-message","-p","-t",$host,"#{pane_pid}");
  my @argv_in;
  if (defined $pid && length $pid && open(my $fh, "<", "/proc/$pid/cmdline")) {
    local $/; my $c = <$fh>; close $fh;
    @argv_in = split /\0/, $c, -1;
    pop @argv_in while @argv_in && $argv_in[-1] eq "";
  }
  my $cmd = $argv_in[0] // "";
  my @parts;
  for my $i (1 .. $#argv_in) {
    my $tok = $argv_in[$i];
    if ($tok =~ / / || $tok =~ /'/) { (my $q = $tok) =~ s/'/'\\''/g; push @parts, "'$q'"; }
    else { push @parts, $tok; }
  }
  my $args = join(" ", @parts);
  my $cwd = readlink("/proc/$pid/cwd") // "";
  my ($f, $d);
  if (defined $outfile && length $outfile) {
    $f = $outfile; ($d = $f) =~ s#/[^/]*$##; $d = "." unless length $d;
  } else {
    my @dd = defs_dirs(); $d = @dd ? $dd[0] : "$ENV{HOME}/.config/tum";
    $f = "$d/$name.util";   # derive the filename from the defs dir + name
  }
  system("mkdir", "-p", $d) unless -d $d;
  open(my $ofh, ">", $f) or do { _tum_err("tum adopt: cannot write $f: $!"); exit 1; };
  print $ofh "command: $cmd\n";
  print $ofh "args: $args\n" if length $args;
  print $ofh "cwd: $cwd\n" if length $cwd;
  # capture exported env vars (valid names, not reserved keys) from /proc/$pid/environ
  my %reserved = map { $_ => 1 } qw(command args cwd slot input use-process-env layout_id focus exit);
  if (defined $pid && length $pid && open(my $ef, "<", "/proc/$pid/environ")) {
    local $/; my $blob = <$ef>; close $ef;
    for my $e (split /\0/, $blob, -1) {
      next unless length $e;
      my ($k, $v) = split /=/, $e, 2;
      next unless defined $k && $k =~ /^[A-Za-z_][A-Za-z0-9_]*$/;
      next if $reserved{$k};
      print $ofh "$k: $v\n";
    }
  }
  close $ofh;
  _init_state($host, $name, $host, "", "", "adopted-named", "close");
  }
  # geometry rework (bug 1): stamp the pane's CURRENT placement — side, anchor,
  # geometry, window dims — so a later hide/flip restores the exact spot.
  state_set($host, "position", geom_side_of($host) // "right");
  geom_capture($host);
  # FEAT-3 (#3): --session <name> parks the adopted pane into the named lot
  # <name> (like --hide, but a user-named lot); the pane leaves the current
  # window. Flip it back with `tum flip <slot>`. --hide + --session parks in
  # <name> (same result); --hide alone parks in the default hidden lot.
  if (length $OPT{session}) {
    ensure_session($OPT{session}) or do { _tum_err("tum adopt: cannot create session $OPT{session}"); exit 1; };
    state_set($host, "session", $OPT{session});
    park($host) or exit 1;
  } elsif ($hide) {
    park($host) or exit 1;   # C4: --hide parks the adopted pane hidden (default lot)
  }
  print "$host\n";
  exit 0;
}
