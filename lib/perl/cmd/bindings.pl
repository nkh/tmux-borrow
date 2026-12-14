use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);

# Two views, parity with bash (issue: suggested vs. registered):
#   tum bindings             — LIVE: what is really registered on this server
#   tum bindings --reference — the project's SUGGESTED keymap (shipped TSV)
# The suggested map is big on purpose; the user takes it as-is, copies and
# edits it, or registers their own file via tum-register-bindings. Both views
# are read-only.

my %TBL_ORDER = (
  "prefix"     => "Entry: <prefix> <key>            (direct bindings)",
  "tum-root"   => "After <prefix> t:             (the tum-root table)",
  "tum-flip"   => "After <prefix> H:             (the flip-flop slot table)",
  "tum-layout" => "After <prefix> t l:          (the layout family)",
  "tum-go"     => "After <prefix> t g:             (the go/view family)",
  "tum-config" => "After <prefix> t c:          (the config family)",
);
my @TBL_ORDER = qw(prefix tum-root tum-flip tum-layout tum-go tum-config);
my $TUM_RE = qr/(^|[^A-Za-z0-9_])tum([^A-Za-z0-9_]|$)/;

# _read_tsv($tsv) -> (rows: [table,key,desc,cmd], in file order)
sub _read_tsv {
  my ($tsv) = @_;
  my @rows;
  open(my $fh, "<", $tsv) or return @rows;
  while (my $line = <$fh>) {
    next if $line =~ /^#/ || $line !~ /\t/;
    chomp $line;
    my @f = split(/\t/, $line, 4);
    next unless defined $f[0] && defined $f[1] && defined $f[2];
    push @rows, [@f];
  }
  close $fh;
  return @rows;
}

# _live_keys() -> hash of "table<TAB>key" => command, from tmux list-keys.
# tum tables in full; prefix entries only when their command runs tum (word
# boundary — tmux's own `prefix t` = clock-mode is not a tum binding).
sub _live_keys {
  my %live;
  for my $t (qw(tum-root tum-flip tum-layout tum-go tum-config)) {
    my $out = tmux("list-keys", "-T", $t);
    next unless defined $out && length $out;
    for my $line (split(/\n/, $out)) {
      next unless $line =~ /^bind-key\s+-T\s+(\S+)\s+(\S+)\s+(.*)$/;
      $live{"$1\t$2"} = $3;
    }
  }
  my $pre = tmux("list-keys", "-T", "prefix");
  if (defined $pre && length $pre) {
    for my $line (split(/\n/, $pre)) {
      next unless $line =~ $TUM_RE;
      next unless $line =~ /^bind-key\s+-T\s+(\S+)\s+(\S+)\s+(.*)$/;
      $live{"$1\t$2"} = $3;
    }
  }
  return %live;
}

# _fmt_row($key,$desc,$cmd) — one listing row; parity with the awk renderer.
sub _fmt_row {
  my ($key, $desc, $cmd) = @_;
  return sprintf("  %-9s %-47s %s\n", $key, $desc, defined($cmd) && length($cmd) ? $cmd : "");
}

# _bindings_ref_body($tsv) — the SUGGESTED keymap, from the shipped TSV.
# Parity with bash _tum_bindings_ref_body (same headers/widths/footer).
sub _bindings_ref_body {
  my ($tsv) = @_;
  my @rows = _read_tsv($tsv);
  my (%rows, %seen);
  for my $r (@rows) {
    my ($tbl, $key, $desc, $cmd) = @$r;
    my $c = (defined $cmd && $cmd ne "-") ? "tum $cmd" : "";
    $rows{$tbl} .= _fmt_row($key, $desc, $c);
    $seen{$tbl} = 1;
  }
  my $body = "tum-borrow key bindings — the SUGGESTED keymap (a project reference)\n\n";
  $body .= "Nothing here is registered until you make it so (see the footer).\n";
  $body .= "tum bindings (no flag) shows what is really registered now.\n";
  for my $t (@TBL_ORDER) {
    next unless $seen{$t};
    $body .= "\n$TBL_ORDER{$t}\n\n$rows{$t}";
  }
  $body .= "\nTake all:   tum-register-bindings --defaults\n";
  $body .= "Or pick:     tum-register-bindings      (copy & edit / own file / unregister)\n";
  $body .= "This listing is read-only: it never runs a binding.\n";
  return $body;
}

# _bindings_live_body($tsv) — what is REALLY registered on this server.
# TSV rows that match a live binding keep their description; anything else
# the user registered is listed with its own action, clearly marked.
sub _bindings_live_body {
  my ($tsv) = @_;
  my @rows = _read_tsv($tsv);
  my %live = _live_keys();
  my (%rows, %seen, %used);
  for my $r (@rows) {
    my ($tbl, $key, $desc, $cmd) = @$r;
    if ($tbl eq "tum-flip" && $key eq "0-9/a-z") {
      # the TSV compresses 36 slot keys into one row
      my $any = grep { $_ =~ /^tum-flip\t/ } keys %live;
      if ($any) {
        $rows{$tbl} .= _fmt_row($key, $desc, (defined $cmd && $cmd ne "-") ? "tum $cmd" : "");
        $seen{$tbl} = 1;
        $used{"$_"} = 1 for grep { $_ =~ /^tum-flip\t/ } keys %live;
        next;
      }
    }
    next unless exists $live{"$tbl\t$key"};
    $rows{$tbl} .= _fmt_row($key, $desc, (defined $cmd && $cmd ne "-") ? "tum $cmd" : "");
    $seen{$tbl} = 1;
    $used{"$tbl\t$key"} = 1;
  }
  my $body = "tum-borrow key bindings — REGISTERED on this server (live)\n\n";
  for my $t (@TBL_ORDER) {
    next unless $seen{$t};
    $body .= "\n$TBL_ORDER{$t}\n\n$rows{$t}";
  }
  my (@extra_rows, %eseen, $extra);
  for my $k (keys %live) {
    next if $used{$k};
    my ($tbl, $key) = split(/\t/, $k, 2);
    push @extra_rows, [$tbl, _fmt_row($key, "(registered; not in the suggested keymap)", $live{$k})];
    $eseen{$tbl} = 1; $extra++;
  }
  if ($extra) {
    $body .= "\nRegistered on this server but not in the suggested keymap:\n\n";
    for my $t (@TBL_ORDER) {
      next unless $eseen{$t};
      $body .= $_->[1] for grep { $_->[0] eq $t } @extra_rows;
    }
  }
  $body .= "\n" . scalar(keys %live) . " binding(s) registered. Suggested keymap: tum bindings --reference\n";
  $body .= "Register / unregister: tum-register-bindings   Read-only: this runs nothing.\n";
  return $body;
}

sub cmd_bindings {
  # Default: LIVE — every tum binding actually registered on this server.
  # --reference: the project's suggested keymap. --popup/-p wraps either view
  # in a read-only display-popup. Read-only in both views; --list is a
  # deprecated alias for the default, kept for back-compat.
  my @argv = @_;
  my ($popup, $reference) = (0, 0);
  for my $a (@argv) {
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("bindings"); }
    elsif ($a eq "--popup" || $a eq "-p") { $popup = 1; }
    elsif ($a eq "--reference" || $a eq "-r") { $reference = 1; }
    elsif ($a eq "--list") { }   # deprecated alias for the default (live stdout)
    else { _tum_err("tum bindings: unknown option: $a"); exit 2; }
  }
  my ($conf, $tsv);
  for my $c ($ENV{TUM_DATA_DIR}, _tum_root() . "/share/tum", _tum_root() . "/scripts") {
    next unless defined $c && length $c;
    $tsv  = "$c/tum-bindings.tsv"  if !defined($tsv)  && -f "$c/tum-bindings.tsv";
    $conf = "$c/tum-bindings.conf" if !defined($conf) && -f "$c/tum-bindings.conf";
  }
  my $body;
  if ($reference) {
    if (defined $tsv) { $body = _bindings_ref_body($tsv); }
    elsif (defined $conf) {
      open(my $fh, "<", $conf) or do { _tum_err("tum bindings: cannot read $conf"); exit 1; };
      $body = sprintf("tum-borrow key bindings — SUGGESTED (from %s):\n\n", $conf);
      while (my $line = <$fh>) {
        next unless $line =~ /^bind-key -T\s+(\S+)\s+(\S+)\s+(.*)$/;
        my ($tbl, $key, $rest) = ($1, $2, $3);
        my $summ;
        if    ($rest =~ /(tum [a-z]+)/)               { $summ = $1; }
        elsif ($rest =~ /(switch-client -T [a-z-]+)/) { $summ = $1; }
        else                                          { $summ = "(shell)"; }
        $body .= sprintf("  %-10s %-7s %s\n", $tbl, $key, $summ);
      }
      close $fh;
    } else { _tum_err("tum bindings: tum-bindings.tsv not found"); exit 1; }
  } else {
    if (defined $tsv) { $body = _bindings_live_body($tsv); }
    else {
      # no TSV — raw list-keys of the tum tables, plus the register hint
      my $empty = 1;
      $body = "tum-borrow key bindings — REGISTERED on this server (live)\n\n";
      for my $t (qw(tum-root tum-flip tum-layout tum-go tum-config)) {
        my $out = tmux("list-keys", "-T", $t);
        next unless defined $out && length $out;
        for my $line (split(/\n/, $out)) {
          next unless length $line;
          $body .= "$line\n"; $empty = 0;
        }
      }
      if ($empty) {
        $body .= "\nNothing registered on this server.\n";
        $body .= "Register the suggested keymap (all of it, a copy, or your own file):\n";
        $body .= "  tum-register-bindings            # menu: take defaults / copy & edit / own file\n";
      }
    }
  }
  if ($popup) {
    # read-only reminder popup; press a key to close. Headless (no client) or
    # popup-unavailable -> fall back to stdout so the list still shows.
    my $clients = tmux("list-clients","-F","#{client_name}");
    if (!defined $clients || !length $clients) { print $body; return 0; }
    my $tmp = "/tmp/tum-bindings-$$-" . int(rand(100000));
    open(my $tf, ">", $tmp) or do { print $body; return 0; };
    print $tf $body; close $tf;
    my $sz = $ENV{TUM_POPUP_SIZE} // tmux("show-options","-v","-g","\@tum-popup-size") // "80x60";
    $sz = "80x60" unless defined $sz && length $sz && $sz =~ /^(\d+)x(\d+)$/;
    my ($w,$h) = ($1,$2);
    $w .= "%" unless $w =~ /%$/;
    $h .= "%" unless $h =~ /%$/;
    my $cmd = "less -eXR '$tmp' 2>/dev/null || { cat '$tmp'; printf '\\n-- press any key to dismiss --'; read -n1 -s 2>/dev/null; }; rm -f '$tmp'";
    tmux("display-popup","-E","-w",$w,"-h",$h,$cmd);
    print $body unless $? == 0;   # popup failed -> stdout fallback
    unlink $tmp;
    return 0;
  }
  print $body;
  return 0;
}
