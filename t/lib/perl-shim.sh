# t/lib/perl-shim.sh — redirect cmd_* to bin/tum.pl so the SAME test steps
# exercise the perl port (sourced at the end of bin/tum when TUM_IMPL=perl).
#
# Why this works without rewriting a single step: every test step does
#   source "$HERE/../bin/tum"
# then calls cmd_borrow / cmd_ls / cmd_cleanup / ... as ordinary bash functions,
# and verifies the result with the state helpers tum_state_get / tum_state_set /
# tum_state_init and the raw _tm wrapper. Those helpers are NOT reimplemented
# per binary — they are thin tmux + @tum-* option wrappers that operate on
# shared pane state, so they read exactly what perl wrote. The ONLY thing that
# differs between the bash and perl implementations is the cmd_* entry-point
# logic, so overriding just those (to shell out to `perl bin/tum.pl <cmd>`)
# is enough to run the whole suite against perl.
#
# Internal bash helpers a few steps call directly (_tum_exit_apply,
# _tum_scan_record, _tum_create_member, _tum_complete, tum_defs_parse, ...)
# stay bash: they are state/tmux wrappers, not command logic, and acting on a
# perl-created pane works because both binaries speak the same @tum-* protocol.
# Steps that use them for setup therefore still pass; steps whose action-under-
# test goes through cmd_* exercise perl.
[ "${TUM_IMPL:-bash}" = "perl" ] || return 0

__tum_shim_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_tum_pl="${TUM_PL:-$__tum_shim_dir/../../bin/tum.pl}"

# _tum_perl <cmd> <args...> — run the perl port; stdout/stderr/exit code pass
# through unchanged so assertions on captured output and $? behave identically.
# The bash `tum` function consumes leading global opts (--dry-run, --color,
# --position, ...) into _TUM_OPT_* globals. We hand the CURRENT values to perl
# via `env` (NOT `export`): exporting would let a temp assignment like
# `_TUM_OPT_DRY_RUN=1 cmd_borrow` PERSIST in the bash shell after the call,
# leaking dry-run (or color/position) into later bare cmd_* calls. `env` passes
# the value at call time without touching the shell variable, so bash's own
# temp-assignment save/restore still works exactly as it does for bash cmd_*.
_tum_perl() {
  # Pass the CURRENT bash _TUM_OPT_* values to perl via env (NOT export — see
  # the file header). Reset is NOT done here: only cmd_borrow/cmd_swap/cmd_toggle
  # call _tum_reset_overrides in bash, so only those shim functions reset (via
  # _tum_perl_reset below). Resetting here would defeat temp assignments like
  # `_TUM_OPT_POSITION=right cmd_command` for commands that DON'T reset (test 59).
  env \
    _TUM_OPT_VERBOSE="${_TUM_OPT_VERBOSE:-0}" \
    _TUM_OPT_POSITION="${_TUM_OPT_POSITION:-}" \
    _TUM_OPT_COLOR="${_TUM_OPT_COLOR:-0}" \
    _TUM_OPT_DRY_RUN="${_TUM_OPT_DRY_RUN:-0}" \
    _TUM_OPT_NO_POPUP="${_TUM_OPT_NO_POPUP:-0}" \
    _TUM_OPT_PICKER="${_TUM_OPT_PICKER:-0}" \
    _TUM_OPT_POPUP_SIZE="${_TUM_OPT_POPUP_SIZE:-}" \
    _TUM_OPT_SESSION="${_TUM_OPT_SESSION:-}" \
    _TUM_OPT_PANE="${_TUM_OPT_PANE:-}" \
    _TUM_OPT_CHECK_SIZE="${_TUM_OPT_CHECK_SIZE:-0}" \
    _TUM_OPT_CHECK_MIN="${_TUM_OPT_CHECK_MIN:-0}" \
    _TUM_OPT_PREVIEW="${_TUM_OPT_PREVIEW:-0}" \
    perl "$_tum_pl" "$@"
}

# _tum_perl_reset: same as _tum_perl but calls _tum_reset_overrides first — used
# ONLY for commands whose bash counterpart calls _tum_reset_overrides at entry
# (cmd_borrow, cmd_swap, cmd_toggle). new/run delegate to cmd_borrow in bash, so
# they reset too. Other commands (flip, tag, close, run, etc.) do NOT reset
# in bash, so they must not reset here either (or temp assignments like
# `_TUM_OPT_POSITION=right cmd_command` are defeated — test 59).
_tum_perl_reset() {
  _tum_reset_overrides
  _tum_perl "$@"
}

# Override every behavioral entry point. The perl CLI parses its own argv
# (global opts + command + args), so each shim is a trivial passthrough.
# Commands marked RESET call _tum_perl_reset (matching bash's _tum_reset_overrides).
for __c in borrow new flip toggle position break close ls status check save \
           restore config push pop tag adopt run select install list remove \
           swap bindings complete help; do
  case "$__c" in
    borrow|new|swap|toggle) eval "cmd_${__c}() { _tum_perl_reset ${__c} \"\$@\"; }" ;;
    *)                           eval "cmd_${__c}() { _tum_perl ${__c} \"\$@\"; }" ;;
  esac
done
# hyphenated perl commands whose bash function name uses an underscore:
cmd_save_window() { _tum_perl save-window "$@"; }
unset __c __tum_shim_dir
