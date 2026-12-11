use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_bindings {
  # `tum bindings` prints the binding table to stdout (from tum-bindings.conf —
  # the same source as the keymap, so the two no longer disagree). `--popup`/`-p`
  # wraps the same text in a read-only display-popup (press a key to close). It
  # NEVER runs anything — it is read-only. `--list` is a deprecated
  # alias for the default (stdout).
  my @argv = @_;
  my $popup = 0;
  for my $a (@argv) {
    if    ($a eq "-h" || $a eq "--help") { return cmd_help("bindings"); }
    elsif ($a eq "--popup" || $a eq "-p") { $popup = 1; }
    elsif ($a eq "--list") { }   # deprecated alias for the default (stdout)
    else { _tum_err("tum bindings: unknown option: $a"); exit 2; }
  }
  my $conf;
  for my $c ($ENV{TUM_DATA_DIR}, _tum_root() . "/share/tum", _tum_root() . "/scripts") {
    next unless defined $c && length $c && -f "$c/tum-bindings.conf";
    $conf = "$c/tum-bindings.conf"; last;
  }
  unless (defined $conf) { _tum_err("tum bindings: tum-bindings.conf not found"); exit 1; }
  open(my $fh, "<", $conf) or do { _tum_err("tum bindings: cannot read $conf"); exit 1; };
  my $body = sprintf("tum-borrow key bindings (edit %s to remap):\n\n", $conf);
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
