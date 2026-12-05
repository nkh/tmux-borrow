use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_flip {
  my @argv = @_;
  local $PREVIEW = _pane_preview();   # PICK-3: pane picker preview (FZF_PREVIEW_*, ANSI-aware)
  my (@targets, $picker, $group);
  for my $a (@argv) {
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("flip"); }
    elsif ($a eq "-P" || $a eq "--picker") { $picker = 1; }
    elsif ($a eq "--group") { $group = 1; }   # A2: flip a whole layout namespace
    elsif ($a eq "--run" || $a eq "--") { _tum_err("tum flip: --run is not accepted (use 'tum borrow --run <cmd>' to run a command)"); exit 2; }
    elsif ($a =~ /^--/) { _tum_err("tum flip: unknown option: $a"); exit 2; }
    else { push @targets, $a; }
  }
  if (defined (my $op = _pane_override())) {   # FEAT-4: --pane <index> / --pane-id <id>
    my $host = current_pane();
    my $hostv = state_getv($op, "host") // "";
    if (length $hostv) { _flip_hide($op) or exit 1; } else { _flip_show($op, $host) or exit 1; }
    _result($op); exit 0;
  }
  my $host = current_pane();
  my $rc = 0;
  if (!@targets) {
    # PICK-4: at most one picker. If >=2 panes are shown beside the host (and the
    # host itself is not a managed pane), _tum_target opens ONE picker and its
    # result (pick OR cancel) is final — never fall through to a second (hidden)
    # picker. With 0/1 shown, _tum_target returns directly, so the hidden step
    # below is the first picker.
    my ($fv,$fs) = state_get($host,"util");
    my $focused_managed = ($fs eq "set");
    my @shown = grep { $_->{host} eq $host } scan_managed();
    if (!$focused_managed && @shown >= 2) {
      my $tgt = _tum_target($host);
      if (defined $tgt && length $tgt && !_tum_is_toggle_pane($tgt)) {
        _flip_hide($tgt) or $rc = 1; _result($tgt); exit $rc;   # picked -> hide, done
      }
      exit 1;            # cancel or a toggle pane was picked -> stop, no second picker
    }
    # context-aware: hide the target if one is shown, else show a hidden one
    my $tgt = _tum_target($host);
    if (defined $tgt && length $tgt && !_tum_is_toggle_pane($tgt)) {
      # PICK-5: hiding the focused borrowed pane -> focus its host (never strand
      # you on the hidden pane). When $tgt is a different pane, focus stays put.
      my $fh = "";
      if ($tgt eq $host) { my ($h,$hs) = state_get($tgt, "host"); $fh = $h if $hs eq "set"; }
      _flip_hide($tgt) or $rc = 1;
      tmux("select-pane","-t",$fh) if length $fh;
      _result($tgt); exit $rc;
    }
    my @hidden = _hidden_reusable($host);
    if (!@hidden) { exit 1; }   # nothing to flip -> silent (rc 1)
    elsif (@hidden == 1) { _flip_show($hidden[0]{pane}, $host) or $rc = 1; _result($hidden[0]{pane}); }
    else {
      my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
      my @picks = tpick_multi("flip: pick a pane", _picker_rows(map { $_->{pane} . "\t" . ls_row($_, \%live) } @hidden));
      if (!@picks) { exit 1; }   # cancel -> silent (rc 1)
      for my $pick (@picks) { _flip_show($pick, $host) or $rc = 1; _result($pick); }
    }
    exit $rc;
  }
  for my $tok (@targets) {
    my @m = _resolve_targets($tok);   # name/ns match -> shown OR hidden panes
    if (@m == 1) {
      my $p = $m[0];
      if ($p->{host} ne "") { _flip_hide($p->{pane}) or $rc = 1; }   # shown -> hide
      else                  { _flip_show($p->{pane}, $host) or $rc = 1; }  # hidden by name -> show
      _result($p->{pane});
    } elsif (@m > 1) {
      # A2: distinguish a layout-GROUP match (every hit shares one non-empty
      # namespace) from a name multi-match. A bare namespace must NOT toggle a
      # whole group by default: without --group it errors with a hint; with
      # --group it flips every match. A name multi-match -> picker.
      my ($is_group, $nsval) = (1, "");
      for my $p (@m) {
        my $lay = $p->{layout} // "";
        my $ns = ($lay =~ /^([^:]+):/) ? $1 : "";
        if ($ns eq "") { $is_group = 0; last; }
        if ($nsval eq "") { $nsval = $ns; }
        elsif ($nsval ne $ns) { $is_group = 0; last; }
      }
      if ($is_group && !$group) {
        # BUG-2: a multi-pane layout without --group -> picker over EVERY pane
        # belonging to that layout (ls rows, per PICK-2); pick the one you mean.
        # (Previously this errored "use --group".)
        my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
        my @picks = tpick_multi("flip: pick a pane", _picker_rows(map { $_->{pane} . "\t" . ls_row($_, \%live) } @m));
        if (!@picks) { $rc = 1; }   # cancel -> silent (rc 1)
        else {
          for my $pick (@picks) {
            my $hv = state_getv($pick, "host") // "";
            if ($hv ne "") { _flip_hide($pick) or $rc = 1; }
            else           { _flip_show($pick, $host) or $rc = 1; }
            _result($pick);
          }
        }
      } elsif ($is_group || $group) {
        for my $p (@m) {
          my $hv = $p->{host} // "";
          if ($hv ne "") { _flip_hide($p->{pane}) or $rc = 1; }
          else           { _flip_show($p->{pane}, $host) or $rc = 1; }
          _result($p->{pane});
        }
      } else {
        # name multi-match -> picker over the matches (showing the ls row), issue 11
        my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
        my @picks = tpick_multi("flip: pick a pane", _picker_rows(map { $_->{pane} . "\t" . ls_row($_, \%live) } @m));
        if (!@picks) { $rc = 1; }   # cancel -> silent (rc 1)
        else {
          for my $pick (@picks) {
            my $hv = state_getv($pick, "host") // "";
            if ($hv ne "") { _flip_hide($pick) or $rc = 1; }
            else           { _flip_show($pick, $host) or $rc = 1; }
            _result($pick);
          }
        }
      }
    } else {
      # no existing pane matches. If the token names a DEFINED utility/layout,
      # borrow (create + show) it — flip's job is "show me this", and a missing
      # instance is just "not yet created". flip lacks borrow's create-time
      # options, so the instance is made with defaults; use `tum borrow` for
      # control. The resolution above already won on any existing pane.
      # BUG-2: a FILE PATH (./dev.layout, /abs/x.util, ~/x/dev.layout) goes
      # straight to `tum borrow` (borrow accepts paths; flip did not). A config-
      # dir name with a .util/.layout suffix is stripped so 'dev' == 'dev.layout'.
      my $base = $tok;
      if ($base =~ m{^/} || $base =~ m{^~/} || $base =~ m{^\./} || $base =~ m{^\.\./} || $base =~ m{/}) {
        cmd_borrow($base); exit 0;
      }
      $base =~ s/\.(util|layout)$//;
      if (defined defs_path($base)) { cmd_borrow($base); exit 0; }
      my $r = _flip_slot($tok, $host); $rc = $r if $r;
    }
  }
  exit $rc;
}
