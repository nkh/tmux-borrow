# t/lib/mock_tmux.bash — optional stubs for tmux subcommands that are awkward to
# exercise against a real server in CI (display-popup needs an attached client).
# Source this AFTER bin/tum to override only the named subcommands for one step.
#
# The stubs record their invocations into _TUM_MOCK_TMUX_LOG so a test can
# assert what tum tried to run. Everything else delegates to the original _tm
# (captured before redefinition) so reads still work against the test server.

if ! declare -p _TUM_MOCK_TMUX_LOG >/dev/null 2>&1; then
  declare -g _TUM_MOCK_TMUX_LOG=()
fi

# Capture the original _tm body and install it as _tm_real (once).
# declare -f prints "_tm ()" (bash 5) or "_tm()" (older); handle both.
if ! declare -F _tm_real >/dev/null 2>&1; then
  _tum_mock_capture="$(declare -f _tm)"
  _tum_mock_capture="${_tum_mock_capture/_tm ()/_tm_real ()}"
  _tum_mock_capture="${_tum_mock_capture/_tm()/_tm_real()}"
  eval "$_tum_mock_capture"
  unset _tum_mock_capture
fi

_tm() {
  case "${1:-}" in
    display-popup)
      _TUM_MOCK_TMUX_LOG+=("display-popup: $*")
      return 0
      ;;
    *)
      _tm_real "$@"
      return $?
      ;;
  esac
}
