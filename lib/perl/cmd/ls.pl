use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub _ls_cmd_for {           # _ls_cmd_for <pid> <pane> -> running command + args (/proc/<pid>/cmdline)
  my ($pid, $pane) = @_;
  if (defined $pid && length $pid && -r "/proc/$pid/cmdline") {
    open my $fh, "<", "/proc/$pid/cmdline" or return tmux("display-message","-p","-t",$pane,"#{pane_current_command}");
    local $/; my $c = <$fh>; close $fh;
    $c = "" unless defined $c;
    $c =~ s/\0/ /g; $c =~ s/ +\z//;
    return $c;
  }
  return tmux("display-message","-p","-t",$pane,"#{pane_current_command}");
}
sub cmd_ls {
  my @argv = @_;
  my ($status_mode,$color,$popup,$tag_filter,$full);
  my @regexes;
  while (@argv) {
    my $a = shift @argv;
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("ls"); }
    elsif ($a eq "--status") { $status_mode=1; }
    elsif ($a eq "--full") { $full=1; }   # FEAT: show Pid + Command (process pid + /proc/<pid>/cmdline)
    elsif ($a eq "--color") { $color=1; }
    elsif ($a eq "--popup"||$a eq "-p") { $popup=1; }   # COMP-2: -u removed (duplicated -p)
    elsif ($a eq "--tag") { $tag_filter = shift(@argv); _tum_err("tum ls: --tag needs a label"), exit 2 unless defined $tag_filter && length $tag_filter; }   # #30: filter by tags:
    elsif ($a =~ /^-/) { _tum_err("tum ls: unknown option: $a"); exit 2; }
    else { push @regexes, $a; }   # COMP-2: positional regexes (OR-ed against util/layout)
  }
  $OPT{color} = 1 if $color;   # --color enables coloring for this invocation
  cleanup_toggle_sessions();
  my @rows = scan_managed();
  # COMP-2: regex positional args — keep only rows whose util OR layout matches
  # any regex (OR-ed). No regex => today's full listing.
  if (@regexes) {
    @rows = grep {
      my ($u,$l) = ($_->{util}//"", $_->{layout}//"");
      my $m = 0; for my $re (@regexes) { ($u =~ /$re/ || $l =~ /$re/) and $m = 1; } $m;
    } @rows;
  }
  if (defined $tag_filter && length $tag_filter) {   # #30: filter by tags:
    @rows = grep {
      my $t = _util_tags($_->{util}); my $m = 0;
      for my $tag (split /,/, $t) { $tag =~ s/^\s+|\s+$//g; $tag eq $tag_filter and $m = 1; } $m;
    } @rows;
  }
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my %sess_seen;
  $sess_seen{$_->{session} || hidden_session()}++ for @rows;
  my $sess_col = scalar(keys %sess_seen) > 1;
  my $tags_col = (defined $tag_filter && length $tag_filter) ? 1
               : (grep { length(_util_tags($_->{util})) } @rows) ? 1 : 0;   # #30
  # terminal width for truncation: only truncate when COLUMNS is explicitly set
  # (bash _tum_ls_table shrinks column widths to fit; we keep full-width columns
  # otherwise so the State column is never cut off — 19/81 rely on it).
  my $termw = (defined $ENV{COLUMNS} && length $ENV{COLUMNS}) ? $ENV{COLUMNS} : 0;
  my $trunc = sub { my $l = shift; return ($termw && length($l) > $termw) ? substr($l, 0, $termw) : $l; };
  if ($status_mode) {
    my %glyph = (shown=>"§", hidden=>"÷", pushed=>"↧", orphan=>"!§", dead=>"†");
    for my $p (@rows) {
      my $st = _state_label($p,\%live);
      $st = "dead" if _exit_dead($p->{pane}, $p->{exit});
      my $g = $glyph{$st} // "?";
      my $code = _state_code($st);
      my $st_out = (length $code) ? _color($code, $st) : $st;
      print $trunc->(sprintf("%s %-14s %s", $g, $p->{util}, $st_out)), "\n";
    }
    return;
  }
  my @head = ("Utility");
  push @head, "Session" if $sess_col;
  push @head, "Layout","Host","Home","Type","Slot","Geom","Age","Pane","Pid","State";
  push @head, "Tags" if $tags_col;   # #30
  push @head, "Command" if $full;   # FEAT: --full adds the running command + args
  unless (@rows) { print "(no managed panes)\n" if $OPT{verbose}; return; }   # 0.10.0: silent unless --verbose
  my @out_lines;
  push @out_lines, $trunc->(join("  ", map { sprintf("%-12s",$_) } @head));
  for my $p (@rows) {
    # PICK-2: the row comes from the ONE shared ls_row formatter (also used by
    # every picker), so ls and the pickers can never drift apart.
    my @base = split /\t/, ls_row($p, \%live);   # util layout host home type slot geom age pane state
    my $code = _state_code($base[9]);
    my $st_out = (length $code) ? _color($code, $base[9]) : $base[9];
    # Pid (always) + Command (only with --full): fetched per-row from the pane
    # itself, so the shared ls_row formatter + pickers stay untouched.
    my $pid = tmux("display-message","-p","-t",$p->{pane},"#{pane_pid}");
    my $cmd = $full ? _ls_cmd_for($pid, $p->{pane}) : "";
    my @row = ($base[0]);
    push @row, ($p->{session} || hidden_session()) if $sess_col;
    push @row, @base[1..8], (length $pid ? $pid : "-"), $st_out;
    push @row, _util_tags($p->{util}) if $tags_col;   # #30
    push @row, (length $cmd ? $cmd : "-") if $full;   # FEAT: command + args
    push @out_lines, $trunc->(join("  ", map { sprintf("%-12s",$_) } @row));
  }
  if ($popup) { _ls_popup(join("\n", @out_lines) . "\n"); }
  else { print join("\n", @out_lines), "\n"; }
}
