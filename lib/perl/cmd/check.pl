use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_check {
  my @argv = @_;
  my $mode = "";
  for my $a (@argv) {
    if    ($a eq "-h"||$a eq "--help") { return cmd_help("check"); }
    elsif ($a eq "--cleanup") { $mode = "cleanup"; }
    elsif ($a eq "--dead")    { $mode = "dead"; }
    elsif ($a eq "--hidden")  { _tum_err("tum check: --hidden is gone (use 'tum close' to remove hidden utilities)"); exit 2; }
    elsif ($a eq "--orphans"||$a eq "--all") { _tum_err("tum check: $a is not accepted (use --cleanup or --dead)"); exit 2; }
    elsif ($a eq "--repair") { _tum_err("tum check: --repair is gone — state is no longer mirrored to the pane title, so there is nothing to sync"); exit 2; }
    else { _tum_err("tum check: unknown option: $a"); exit 2; }
  }
  my @rows = scan_managed();
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my ($found, $reaped) = (0, 0);
  for my $p (@rows) {
    my $id = $p->{pane}; my $hostv = $p->{host};
    if ($mode eq "") {                         # read-only orphan report
      next if $hostv eq "";
      next if $live{$hostv};
      printf "! %-14s host=%s gone (pane %s)\n", $p->{util}, $hostv, $id;
      $found = 1;
    }
    elsif ($mode eq "cleanup") {               # re-home orphans
      if ($hostv ne "" && !$live{$hostv}) {
        ensure_session(hidden_session());
        tmut("move-pane","-s",$id,"-t",hidden_session().":") and state_set($id,"host","");
        $reaped++;
      }
    }
    elsif ($mode eq "dead") {                  # kill exited panes (exit policy gates the reap)
      my $dead = tmux("display-message","-p","-t",$id,"#{pane_dead}");
      next unless defined $dead && $dead eq "1";
      my $ex = $p->{exit}; $ex = "close" unless defined $ex && length $ex;
      my $reap = 1;
      if    ($ex eq "keep") { $reap = 0; }
      elsif ($ex eq "keep:failed") { my $st = tmux("display-message","-p","-t",$id,"#{pane_dead_status}"); $reap = 0 unless defined $st && $st eq "0"; }
      if ($reap) { state_wipe($id); tmut("kill-pane","-t",$id); $reaped++; }
    }
  }
  _say("reaped %d pane(s)\n", $reaped);
  exit $found;
}
