use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_select {   # cmd_select [slot|regex] [--picker] — switch focus to a pane (FEAT-1)
  # <slot> (a number) is the tum slot (Slot column in `tum ls`) — exact match, all
  # sessions. A non-number arg is a regex on the utility full name; one match
  # selects, several open a picker, none errors. No arg / --picker opens a picker
  # over every managed pane in the CURRENT window. Not layout-scoped.
  my @argv = @_;
  local $PREVIEW = _pane_preview();
  my ($picker, $arg, $visible, $show);
  for my $a (@argv) {
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("select"); }
    elsif ($a eq "-P"||$a eq "--picker") { $picker = 1; }
    elsif ($a eq "--visible-only") { $visible = 1; }      # #12: filter to shown utilities
    elsif ($a eq "--show") { $show = 1; }                  # #12: switch to target's window (inherent in focus)
    elsif ($a =~ /^-/) { _tum_err("tum select: unknown option: $a"); exit 2; }
    else { $arg = $a; }
  }
  my $host = current_pane();
  my $win = tmux("display-message","-p","-t",$host,"#{window_id}");
  my %live;
  %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}") if $visible;
  my $vis = sub { my $p=shift; return (defined $p->{host} && length $p->{host} && !$p->{push} && $live{$p->{host}}) ? 1 : 0; };
  if (defined $arg && length $arg) {
    my @hits;
    if ($arg =~ /^[0-9]+$/) {   # exact tum slot
      @hits = grep { ($_->{slot}//"") eq $arg } scan_managed();
    } else {                    # regex on the utility full name
      @hits = grep { (full_name($_) // "") =~ /$arg/ } scan_managed();
    }
    @hits = grep { $vis->($_) } @hits if $visible;
    my $n = scalar @hits;
    if    ($n == 0) { _tum_err("tum select: no pane matches '$arg'"); exit 1; }
    elsif ($n == 1) { _select_focus($hits[0]{pane}); exit 0; }
    else {
      my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
      my @pick = tpick_multi("select: pick a pane", _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @hits));
      exit 1 unless @pick;
      _select_focus($pick[0]); exit 0;
    }
  }
  # no arg OR --picker: a picker over managed panes. Default = CURRENT window.
  # With --visible-only (#12): ALL sessions, filtered to shown utilities.
  $ENV{TUM_IN_POPUP} = 1 unless $picker;
  my @cands = grep {
    if ($visible) { $vis->($_); }
    else { my $pw = tmux("display-message","-p","-t",$_->{pane},"#{window_id}"); (defined $win && defined $pw && $pw eq $win); }
  } scan_managed();
  my $cn = scalar @cands;
  if    ($cn == 0) { _tum_err($visible ? "tum select: no visible panes to select" : "tum select: no panes to select in this window"); exit 1; }
  elsif ($cn == 1) { _select_focus($cands[0]{pane}); exit 0; }
  else {
    my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
    my @pick = tpick_multi("select: pick a pane", _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @cands));
    exit 1 unless @pick;
    _select_focus($pick[0]); exit 0;
  }
}
