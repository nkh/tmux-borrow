use strict; use warnings;
our ($TUM_VERSION, %OPT, %DEF, %READ_SUBS, @STATE_FIELDS, $SCAN_FMT, %SIDE_FLAGS, %DEF_SPECIAL, $PREVIEW, %CMD, %_INPUTS, %_COL, @CFG_ORDER, @CFG_DEFAULTS, @CFG_STATUS, %BLURB);
sub cmd_install {
  my ($type, @rest) = _parse_type_opt("install", @_);
  my $file = $rest[0];
  (defined $file && length $file) or do { _tum_err("tum install: usage: tum install <file> [--type layout|util]"); exit 2; };
  -f $file or do { _tum_err("tum install: no such file: $file"); exit 1; };
  my $base = basename($file);
  $base =~ /\./ or do { _tum_err("tum install: '$file' has no .layout/.util extension (use --type)"); exit 2; };
  my ($name, $ext) = $base =~ /^(.+)\.([^.]+)$/;
  if (!defined $type || !length $type) {
    if    ($ext eq "layout") { $type = "layout"; }
    elsif ($ext eq "util")   { $type = "util"; }
    else { _tum_err("tum install: cannot infer --type from '.$ext' (use --type layout|util)"); exit 2; }
  }
  ($type eq "layout" || $type eq "util") or do { _tum_err("tum install: --type must be layout or util (got '$type')"); exit 2; };
  my $dd = datadir();
  my $sub = $type eq "layout" ? "layouts" : "utils";
  -d "$dd/$sub" or mkdir "$dd/$sub" or do { _tum_err("tum install: cannot create '$dd/$sub'"); exit 1; };
  my $dest = "$dd/$sub/$name.$type";
  copy($file, $dest) or do { _tum_err("tum install: copy failed: $!"); exit 1; };
  _result($dest);
  print STDERR "installed: $name ($type) -> $dest\n";
}
