use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_borrow {
  my @argv = @_;
  local $PREVIEW = _pane_preview();   # PICK-3: pane picker preview (FZF_PREVIEW_*, ANSI-aware)
  my ($name, $owned, $fresh, %bopts, $adhoc, $sep, $bg, $opt_name, $picker, @adhoc_cmd);
  my $i = 0;
  while ($i < @argv) {
    my $a = $argv[$i];
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("borrow"); }
    elsif ($a eq "--owned") { $owned = 1; }            # bind the instance to this host (home=host)
    elsif ($a eq "--bg" || $a eq "--background" || $a eq "--hidden") { $bg = 1; }   # adhoc: create hidden (issue 13; --hidden alias)
    elsif ($a eq "-P" || $a eq "--picker") { $picker = 1; }   # pop up .util/.layout from config dir (+ path)
    elsif ($a eq "--name") { die "tum borrow: --name needs a value\n" unless $i+1 < @argv; $opt_name = $argv[$i+1]; $i++; }
    elsif ($a eq "--new") { $fresh = 1; }   # MERGE-3 (reconciled): force a fresh named instance (no reuse); --fresh/--__fresh removed
    elsif ($a eq "--fresh" || $a eq "--__fresh") { _tum_err("tum borrow: $a is gone — use 'tum borrow --new <name>' or 'tum borrow --run <name>' to force a fresh named instance (MERGE-3)"); exit 2; }
    elsif ($a eq "-f" || $a eq "--profile") { $i++; $OPT{deffile} = $argv[$i]; }
    elsif ($a eq "-t" || $a eq "--tag" || $a eq "--slot") { $i++; $bopts{tag} = $argv[$i]; }
    elsif ($a eq "-s" || $a eq "--set") { $i++; push @{$bopts{sets}}, $argv[$i]; }
    elsif ($a eq "-p" || $a eq "--position" || $a eq "--side") { $i++; $OPT{position} = $argv[$i]; }
    elsif ($a eq "--check-size") { $OPT{check_size} = 1; }          # #29: warn if the destination pane is below the minimum
    elsif ($a eq "--check-minimum-size") { $OPT{check_min} = 1; }   # #29: refuse (exit non-zero) instead of warn
    elsif ($a eq "--preview" || $a eq "-i" || $a eq "--interactive") { $OPT{preview} = 1; }   # #28 + geometry rework: interactive placement; --preview legacy alias
    elsif ($a eq "--" || $a eq "--run") { $sep = $a; $adhoc = 1; $i++; @adhoc_cmd = @argv[$i..$#argv]; last; }
    else { $name //= $a; }
    $i++;
  }
  # F11: validate user-supplied slots / --set values before they are stamped
  # onto @tum-* options (reject control/';'/'=' that would corrupt the scan).
  _valid_or_die($bopts{tag}, "slot (--tag)") if defined $bopts{tag};
  if ($bopts{sets}) { for my $s (@{$bopts{sets}}) {
    die "tum borrow: --set needs key=value: $s\n" unless $s =~ /=/;
    _valid_or_die(substr($s, index($s,"=")+1), "set value");
  }}
  # FEAT-3 (#3): --session <name> creates the utility directly in the NAMED lot
  # <name> (a new window there, @tum-host empty) — like --bg, but a user-named
  # lot. Flip it into a host later with `tum flip <name>`. Reuse is idempotent
  # (same as --bg). --owned is refused; layouts are refused (multiple panes).
  if (length $OPT{session}) {
    if ($owned) { _tum_err("tum borrow: --owned and --session are mutually exclusive (an owned instance lives in the host session)"); exit 2; }
    ensure_session($OPT{session}) or do { _tum_err("tum borrow: cannot create session $OPT{session}"); exit 1; };
    $OPT{pool_session} = $OPT{session};
    $bg = 1;   # route every create path through the pooled create (lands in the named lot)
  }
  $OPT{bg} = $bg;   # seen by adhoc_create / borrow_create: create in the pool directly
  my $host = current_pane();
  if ($adhoc) {
    # MERGE-3: 'tum borrow --run <name>' (a single arg that names a DEFINED
    # utility, no explicit name before --run) creates a fresh NAMED instance
    # (no reuse) — the replacement for the removed --fresh/--new/--__fresh.
    # '-- <cmd...>' / '--run <cmd...>' (not a utility) is still adhoc.
    if ($sep eq "--run" && @adhoc_cmd == 1 && !defined $opt_name && !defined $name
        && defined defs_path($adhoc_cmd[0])) {
      my $home = $owned ? $host : "";
      my $pane = borrow_create($adhoc_cmd[0], $host, $home, $bopts{tag}, $bopts{sets});
      _result($pane); exit 0;
    }
    die "tum borrow: $sep needs a command\n" unless @adhoc_cmd;
    my $an = $opt_name // $name // basename($adhoc_cmd[0]) // "adhoc";
    _valid_or_die($an, "adhoc name");
    my $home = $owned ? $host : "";
    my $aslot = _slot_for($host, $bopts{tag});   # adhoc gets a flip slot (parity with bash)
    # --bg: adhoc_create (with $OPT{bg}) creates directly in the pool (hidden
    # session, host empty) — no host split, no flash, no park.
    my $pane = adhoc_create($host,$home,$an,$aslot,@adhoc_cmd);
    _result($pane); return;
  }
  # --picker: pop up every .util/.layout from the config dir (and, if a path arg
  # was given, from that directory too) and load the pick. `tum borrow --picker`
  # lists the config dir; `tum borrow --picker examples/` also lists examples/.
  if ($picker) {
    my $ppath = "";
    if (defined $name && -d $name) { $ppath = $name; $name = undef; }
    my $pick = _pick_def_path($ppath);
    exit 1 unless defined $pick && length $pick;
    $OPT{deffile} = $pick;
    $name = basename($pick); $name =~ s/\.(util|layout)$//;
  }
  unless (defined $name) {
    if ($OPT{deffile}) { $name = basename($OPT{deffile}); $name =~ s/\.(util|layout)$//; }
    else {
      my @defs; for my $d (defs_dirs()) { push @defs, map { basename($_); $_ } bsd_glob("$d/*.util"); }
      my @names = map { my $n = basename($_); $n =~ s/\.(util|layout)$//; $n } @defs;
      $name = tpick("borrow: pick a utility or layout", @names) or do { exit 1; };   # cancel -> silent
    }
  }
  # F11: validate the resolved name (file paths are exempt — they may carry
  # directory chars); rejects control/';'/'=' before the pane is stamped.
  unless (-f $name) { _valid_or_die($name, "utility name"); }
  if (!$OPT{deffile} && ($name =~ /\.(util|layout)$/ || -f $name)) {
    $OPT{deffile} = $name;
    $name = basename($name); $name =~ s/\.(util|layout)$//;   # util = basename, no ext
  }
  my $home = $owned ? $host : "";
  # layouts: multi-member borrow (parity with bash _tum_borrow_layout).
  my $def = $OPT{deffile} // defs_path($name);
  if (defined $def && $def =~ /\.layout\z/) {
    die "tum borrow: --position applies to utilities, not layouts\n" if $OPT{position};
    die "tum borrow: --preview applies to utilities, not layouts\n" if $OPT{preview};
    if ($bg) { _tum_err("tum borrow: --bg does not apply to layouts (a layout is multiple panes)"); exit 2; }
    print STDERR "tum borrow: warning -- --set ignored for layouts\n" if $bopts{sets};
    my $gslot = borrow_layout($name, $host, $home, $bopts{tag});
    print "$gslot\n"; return;
  }
  if ($OPT{preview}) {   # #28: interactive placeholder preview (always create, no reuse)
    borrow_preview($name, $host, $home); return;
  }
  if ($owned || $fresh) {   # --owned (home=host) or --new (fresh pool instance): always create, no reuse
    my $pane = borrow_create($name,$host,$home,$bopts{tag},$bopts{sets});
    _result($pane); return;
  }
  my ($act,$p) = resolve_action($name);
  if    ($act eq "none")   { _result($p->{pane}); }
  elsif ($act eq "show")   { if (!$p) { exit 1; } $bg || borrow_show($p->{pane},$host); _result($p->{pane}); }   # --bg: leave hidden; cancel -> silent
  else                     { my $pane = borrow_create($name,$host,$home,$bopts{tag},$bopts{sets}); _result($pane); }
}
