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
  # geometry rework: keep the pane's CURRENT size across the reposition —
  # capture before parking, rejoin beside the host at the recorded size
  # (join -l), so `tum position` no longer flashes through a 50/50 split.
  # The -l value is clamped to the host's region (host - floor) so a tall
  # bottom/top placement can never crush the host to 1 row ("pane too small").
  tum_geom_capture "$pane"
  local g W H floor fw fh hw hh
  local -a jl=()
  g="$(tum_state_get "$pane" geometry 2>/dev/null)" || true
  floor="$(_tum_geom_floor)"; fw="${floor%x*}"; fh="${floor#*x}"
  hw="$(_tm display-message -p -t "$host" '#{pane_width}' 2>/dev/null)" || true
  hh="$(_tm display-message -p -t "$host" '#{pane_height}' 2>/dev/null)" || true
  if [[ "$g" =~ ^([0-9]+)x([0-9]+)$ ]]; then
    W="${BASH_REMATCH[1]:-0}"; H="${BASH_REMATCH[2]:-0}"
    if [[ "$side" == top || "$side" == bottom ]]; then
      if [[ "$hh" =~ ^[0-9]+$ ]] && (( H > hh - fh )); then H=$(( hh - fh )); fi
      [[ "$H" -gt 0 ]] && jl=(-l "$H")
    else
      if [[ "$hw" =~ ^[0-9]+$ ]] && (( W > hw - fw )); then W=$(( hw - fw )); fi
      [[ "$W" -gt 0 ]] && jl=(-l "$W")
    fi
  fi
  _tm_move "$pane" "$(tum_hidden_session):" \
    || { _tum_err "tum position: could not park pane $pane (move-pane failed)"; return 1; }
  tum_state_set "$pane" host ""
  if ! _tm join-pane "${sflags[@]}" "${jl[@]}" -s "$pane" -t "$host" -d 2>/dev/null; then
    # the sized join can fail in a too-small window ("pane too small") — fall
    # back to the plain 50/50 join on the SAME side; if that also fails, restore
    # the pane to any workable side (never leave it parked with the binding
    # cleared: the next command would resolve the pane as its own host).
    if ! _tm join-pane "${sflags[@]}" -s "$pane" -t "$host" -d 2>/dev/null \
       && ! _tm join-pane -v -s "$pane" -t "$host" -d 2>/dev/null \
       && ! _tm join-pane -h -s "$pane" -t "$host" -d 2>/dev/null; then
      _tum_err "tum position: could not rejoin pane $pane beside $host (join-pane failed)"
      tum_state_set "$pane" host "$host"
      return 1
    fi
  fi
  tum_state_set "$pane" host "$host"
  tum_state_set "$pane" position "$side"        # sticky position (Step 24)
  tum_state_set "$pane" anchor "$host"          # repositioned beside the host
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
