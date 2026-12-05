#!/usr/bin/env bash
# examples/adhoc-cli.sh — create a utility DIRECTLY on the command line, no .util file.
#
# This is the ad-hoc path: `tum borrow --new`/`tum borrow` followed by `-- <command...>`
# runs the command in a new managed pane you can then flip / position / close
# like any utility, without writing a definition first.
#
# Run FROM INSIDE a tmux session. First put `tum` on PATH (make install, or
#   export PATH=$PWD/bin:$PWD/scripts:$PATH), then:
#     tmux new -s adhoc
#     ./examples/adhoc-cli.sh
set -uo pipefail
die() { echo "adhoc-cli: $*" >&2; exit 1; }
command -v tum  >/dev/null || die "tum not on PATH (run 'make install' or export PATH=\$PWD/bin:\$PATH)"
command -v tmux >/dev/null || die "tmux not on PATH"
[[ -n "${TMUX:-}" ]] || die "run me from inside tmux:  tmux new -s adhoc && ./examples/adhoc-cli.sh"

cat <<'EOF'
==> AD-HOC UTILITIES FROM THE COMMAND LINE  (no .util file needed)

The form is:   tum borrow --new   [NAME] -- COMMAND [ARGS...]    # owned by this host
               tum borrow [NAME] -- COMMAND [ARGS...]   # pool (reusable by name)

  • `--` (or `--run`, its synonym) separates tum flags from the command to run.
  • No NAME  -> the utility is named after the command's basename.
  • NAME     -> honored as the utility name (so `tum flip <slot>` / `tum position <side> <name>` work).

Examples you can run right now (this script will run a couple for you):

  tum borrow --new -- htop                       # owned utility named 'htop'
  tum borrow --new logs -- tail -F /var/log/syslog   # owned utility NAMED 'logs'
  tum borrow -- bash                    # pool bash pane
  tum borrow --run bash                 # --run is a synonym for --
  tum borrow --new db -- bash -lc 'psql -h pg -U postgres'   # owned 'db' running psql
  tum borrow --new watch -- bash -lc 'while true; do clear; date; ls -la; sleep 1; done'

==> demo run: an owned ad-hoc 'clock' utility (safe, runs anywhere)
EOF

# A safe ad-hoc utility that needs no special files: a clock that clears + prints date.
# Owned by this host, named 'clock' (the explicit name before --).
pane="$(tum borrow --new clock -- bash -lc 'while true; do clear; printf "\\n  ad-hoc utility \\"clock\\" — %s\\n\\n" "$(date)"; sleep 1; done' 2>&1)" \
  || die "tum borrow --new -- ... failed: $pane"
echo "created ad-hoc owned utility 'clock' -> pane $pane"
echo
echo "try it now:"
echo "  tum flip            # hide / show clock"
echo "  tum position left clock   # move it to the left (named, no chooser)"
echo "  tum ls              # see it listed as util=clock, src=adhoc"
echo "  tum close           # pick 'clock' in the multi-picker and kill it"
