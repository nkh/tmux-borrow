# lib/cmd/position.sh — the cmd_position command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tum_position() {
  local pane="$1" host="$2" side="$3"
  local -a sflags=()
  local flags
  # F13: check _tum_side_flags' exit directly. `read -ra sflags <<< "$(...)"` always
  # exits 0 (read succeeds on empty input), so the old guard never fired for a
  # bad side; a bad side then produced an empty sflags[] and a malformed join-pane.
  flags="$(_tum_side_flags "$side")" || { _tum_err "tum: bad side '$side'"; return 1; }
  [[ -n "$flags" ]] || { _tum_err "tum: bad side '$side'"; return 1; }
  read -ra sflags <<< "$flags"
  tum_ensure_hidden
  tum_geom_capture "$pane"
  _tm_move "$pane" "$(tum_hidden_session):" \
    || { _tum_err "tum position: could not park pane $pane (move-pane failed)"; return 1; }
  tum_state_set "$pane" host ""
  _tm join-pane "${sflags[@]}" -s "$pane" -t "$host" -d \
    || { _tum_err "tum position: could not rejoin pane $pane beside $host (join-pane failed)"; return 1; }
  tum_state_set "$pane" host "$host"
  tum_state_set "$pane" position "$side"        # sticky position (Step 24)
  tum_geom_capture "$pane"                      # record the new geometry
}

cmd_position() {                          # cmd_position <side> [target...] — reposition shown pane(s) (0.9.0)
  local side="${1:-}" pane host rc=0
  shift 2>/dev/null || true
  [[ "$side" =~ ^(right|left|top|bottom)$ ]] \
    || { _tum_err "tum position: usage: tum position <right|left|top|bottom> [target...]"; return 2; }
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: reposition the explicit pane id
    local _op; _op="$(_tum_pane_override)" || return $?
    pane="$_op"
    host="$(tum_state_get "$pane" host 2>/dev/null)"
    [[ -n "$host" ]] || host="$(tum_current_pane)"
    _tum_position "$pane" "$host" "$side" || return 1
    _tum_result "$pane"; return 0
  fi
  if [[ $# -eq 0 ]]; then
    # no target -> the focused / target pane; reposition beside ITS host
    pane="$(tum_target "position: pick a pane" 2>/dev/null)"
    if [[ -z "$pane" ]]; then
      return 1
    fi
    host="$(tum_state_get "$pane" host 2>/dev/null)"
    [[ -n "$host" ]] || host="$(tum_current_pane)"
    _tum_position "$pane" "$host" "$side" || return 1
    _tum_result "$pane"; return 0
  fi
  # one or more targets: resolve each by name/glob and reposition beside its host
  local t
  for t in "$@"; do
    pane="$(_tum_target_resolve "$t" 2>/dev/null)"
    if [[ $? -eq 0 && -n "$pane" ]]; then
      host="$(tum_state_get "$pane" host 2>/dev/null)"
      [[ -n "$host" ]] || host="$(tum_current_pane)"
      _tum_position "$pane" "$host" "$side" || rc=1
      _tum_result "$pane"
    else
      echo "tum position: '$t' is not shown here" >&2; rc=1
    fi
  done
  return $rc
}
