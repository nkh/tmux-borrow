use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_tag {
  # A3: tum tag <ref> <newtag> | <newtag> | --pane <id> <newtag>
  # <ref> finds the pane (current tag OR util name, exact). Multi-match -> picker.
  # <newtag> must be globally free or the rename is refused.
  my @argv = @_;
  local $PREVIEW = _pane_preview();   # PICK-3: pane picker preview (FZF_PREVIEW_*, ANSI-aware)
  my $ref = shift @argv // "";
  my $newtag = shift @argv;
  my $pane;

  if ($OPT{pane} && length($OPT{pane})) {           # C2: --pane <id> <newtag>
    $newtag = $ref; $ref = "";
    length($newtag) or do { _tum_err("tum tag: usage: tum tag --pane <id> <newtag>"); exit 2; };
    valid_name($newtag) or die "tum tag: bad tag '$newtag'\n";
    $pane = $OPT{pane};
    $pane =~ /^%\d+$/ or do { _tum_err("tum tag: --pane needs a pane id like %5 (got '$pane')"); exit 2; };
    # verify the pane exists + is managed (scan_panes lists every live pane)
    my $exists = 0;
    for my $p (scan_panes()) { $exists = 1, last if $p->{pane} eq $pane; }
    $exists or do { _tum_err("tum: --pane $pane does not exist"); exit 2; };
    my $managed = 0;
    for my $p (scan_managed()) { $managed = 1, last if $p->{pane} eq $pane; }
    $managed or do { _tum_err("tum: --pane $pane is not a tum-managed pane"); exit 2; };
  } elsif (defined $newtag && length $newtag) {      # two-arg: <ref> <newtag>
    valid_name($ref) or die "tum tag: bad ref '$ref'\n";
    valid_name($newtag) or die "tum tag: bad tag '$newtag'\n";
    my @hits;
    for my $p (scan_managed()) {
      my $s = $p->{slot} // "";
      my $u = $p->{util} // "";
      push @hits, $p if $s eq $ref || $u eq $ref;
    }
    my $n = scalar @hits;
    if ($n == 0) { _tum_err("tum tag: no pane matches '$ref' (no tag or utility named '$ref')"); exit 1; }
    elsif ($n == 1) { $pane = $hits[0]{pane}; }
    else {   # multi-match -> picker (PICK-2: full tum ls rows)
      my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
      my @pick = tpick_multi("tag: pick a pane to retag to '$newtag'", _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @hits));
      exit 1 unless @pick;        # cancelled
      $pane = $pick[0];
    }
  } else {                                          # one-arg: <newtag> — resolve the target (BUG-1)
    $newtag = $ref; $ref = "";
    length($newtag) or do { _tum_err("tum tag: usage: tum tag <ref> <newtag>  |  tum tag <newtag>  |  tum tag --pane <id> <newtag>"); exit 2; };
    valid_name($newtag) or die "tum tag: bad tag '$newtag'\n";
    # BUG-1: focused borrowed pane first (tum_target covers focused + shown), then
    # a single hidden reusable utility, then a picker over the hidden set, else error.
    my $_host = current_pane();
    $pane = _tum_target($_host, "tag: pick a pane to retag to '$newtag'");
    if (!(defined $pane && length $pane)) {
      my @hidden = _hidden_reusable($_host);
      my $hn = scalar @hidden;
      if    ($hn == 0) { _tum_err("tum tag: no borrowed pane focused here (or name one: tum tag <ref> <newtag>)"); exit 1; }
      elsif ($hn == 1) { $pane = $hidden[0]{pane}; }
      else {   # multi hidden -> picker (PICK-2: full tum ls rows)
        my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
        my @pick = tpick_multi("tag: pick a pane to retag to '$newtag'", _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @hidden));
        exit 1 unless @pick;        # cancelled
        $pane = $pick[0];
      }
    }
  }

  # A3: global uniqueness — refuse if another pane already owns <newtag>.
  if (_slot_is_taken($newtag, $pane)) {
    _tum_err("tum tag: tag '$newtag' is already in use by another utility"); exit 1;
  }
  state_set($pane,"slot",$newtag); print "$pane\n";
}
