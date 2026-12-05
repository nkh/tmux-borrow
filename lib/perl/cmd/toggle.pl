use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_toggle {
  my @argv = @_;
  my ($name, $adhoc_name, $owned, $hidden);
  my @adhoc;
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("toggle"); }
    elsif ($a eq "-n" || $a eq "--new") { $owned = 1; }
    elsif ($a eq "-P" || $a eq "--picker") { }   # accepted for consistency
    elsif ($a eq "--bg" || $a eq "--background" || $a eq "--hidden") { $hidden = 1; }   # C5
    elsif ($a eq "--name") {   # C5: name an ad-hoc side-pane
      $adhoc_name = shift @argv;
      (defined $adhoc_name && length $adhoc_name) or do { _tum_err("tum toggle: --name needs a value"); exit 2; };
    }
    elsif ($a eq "--" || $a eq "--run") { push @adhoc, @argv; @argv = (); }   # C5: ad-hoc command (parity with borrow/run)
    elsif ($a =~ /^-/) { _tum_err("tum toggle: unknown option: $a"); exit 2; }
    else { $name //= $a; }
  }
  # C5/A3: reject conflicting option combos BEFORE the existing-pane lookup, so
  # `tum toggle <util> --hidden` / `-- <cmd>` / `--name` errors even when a
  # toggle pane already exists (otherwise the lookup short-circuits the check
  # and the conflict is silently swallowed — test 97 E).
  if (defined $name && length $name && (defined $adhoc_name || $hidden || @adhoc)) {
    _tum_err("tum toggle: --name/--hidden/-- <cmd> are for ad-hoc side-panes; use them without a utility name"); exit 2;
  }
  my $host = current_pane();
  my $tid = toggle_session($host);
  my $pane;
  for my $p (scan_managed()) { $pane = $p->{pane}, last if defined $p->{session} && $p->{session} eq $tid; }
  if ($pane) {
    my ($hv,$hs) = state_get($pane,"host");
    if ($hs eq "set") { park($pane) or exit 1; }
    else              { unpark($pane,$host) or exit 1; }
    print "$pane\n"; exit 0;
  }
  ensure_session($tid);
  if (defined $name && length $name) {
    # named definition (existing). Ad-hoc flags already rejected above.
    my $home = $owned ? $host : "";
    $pane = borrow_create($name, $host, $home);   # borrow_create returns id (no stdout)
  } else {
    # ad-hoc side-pane (C5: -- <cmd>, --hidden, --name); default bash. Same
    # adhoc_create call the old hardcoded path made, so bare `tum toggle` is
    # unchanged; --hidden parks it, --name names it, -- <cmd> runs something else.
    my @cmd = @adhoc ? @adhoc : ("bash");
    my $aname = (defined $adhoc_name && length $adhoc_name) ? $adhoc_name : $cmd[0];
    $aname =~ s#.*/##; $aname = "adhoc" unless length $aname;
    $pane = adhoc_create($host, $host, $aname, _slot_for($host), @cmd);
    if ($hidden && defined $pane) {
      park($pane) or do { _tum_err("tum toggle: created '$aname' but could not park it (--hidden)"); exit 1; };
    }
  }
  state_set($pane,"session",$tid) if $pane;
  print(($pane // "")."\n");
  exit 0;
}
