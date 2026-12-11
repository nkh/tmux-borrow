use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_config {
  my @argv = @_;
  my $cfg = _config_file();
  while (@argv) {
    my $a = $argv[0];
    last unless $a eq "--list" || $a eq "--schema" || $a eq "-h" || $a eq "--help" || $a eq "--load" || $a eq "--init";
    shift @argv;
    return cmd_help("config") if $a eq "-h" || $a eq "--help";
    if ($a eq "--load") { _config_load($cfg); print STDERR "tum config: loaded $cfg\n"; return; }
    if ($a eq "--init") { _config_init($cfg); return; }
  }
  my $key = shift @argv;
  unless (defined $key) {
    printf "%-18s %-20s %-20s %s\n", "KEY", "VALUE", "DEFAULT", "STATUS";
    for my $i (0..$#CFG_ORDER) {
      my $k = $CFG_ORDER[$i];
      my $cur = tmux("show-options","-g","-v","\@tum-$k"); chomp $cur if defined $cur;
      $cur = "(unset)" unless defined $cur && length $cur;
      printf "%-18s %-20s %-20s %s\n", $k, $cur, $CFG_DEFAULTS[$i], $CFG_STATUS[$i];
    }
    my %seen; @seen{@CFG_ORDER} = ();
    for my $line (split /\n/, tmux("show-options","-g")) {
      next unless $line =~ /^\@tum-(\S+)\s+(.*)$/;
      my ($k, $v) = ($1, $2);
      next if exists $seen{$k};
      next if $k eq "config-loaded";   # internal autoload stamp (a timestamp, not user config)
      printf "%-18s %-20s %-20s %s\n", $k, $v, "-", "custom";
    }
    return;
  }
  my $val = shift @argv;
  unless (defined $val) {
    my $v = tmux("show-options","-g","-v","\@tum-$key");
    exit 1 unless $? == 0 && length $v;
    print "$v\n"; return;
  }
  die "tum: bad config key '$key'\n" unless valid_name($key);
  tmut("set-option","-g","\@tum-$key",$val) or do { _tum_err("tum config: could not set \@tum-$key"); exit 1; };
  _config_write($cfg, $key, $val);
  _say("tum config: \@tum-%s=%s (live; saved to %s)\n", $key, $val, $cfg);
}
