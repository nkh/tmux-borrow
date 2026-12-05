# lib/cmd/flip.sh — the cmd_flip command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tum_flip_hide() {                         # _tum_flip_hide <pane> -> stash, host cleared, geom captured
  tum_park "$1"
}

# _tum_flip_picker -> list every flippable pane for the current host (shown +
# hidden, per the --picker rule) and flip the picked one.
_tum_flip_picker() {
  local host="$1" id line hostv pushv homev allhost pick
  local -a cands=()
  local -A _TUM_REC=()
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    pushv="${_TUM_REC[push]}"
    [[ -z "$pushv" ]] || continue
    _tum_is_toggle_pane "$id" && continue
    hostv="${_TUM_REC[host]}"
    homev="${_TUM_REC[home]}"
    if [[ -n "$hostv" && "$hostv" == "$host" ]]; then cands+=("$id")
    elif [[ -z "$hostv" ]] && { [[ -z "$homev" ]] || [[ "$homev" == "$host" ]]; }; then cands+=("$id")
    fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#cands[@]}" in
    0) return 1 ;;                       # nothing to flip -> silent (rc 1: no-op, non-zero)
    1) _tum_flip_target "${cands[0]}" 2>/dev/null || { local h; h="$(tum_state_get "${cands[0]}" host)"; [[ -n "$h" ]] && _tum_flip_hide "${cands[0]}" || _tum_flip_show "${cands[0]}" "$host"; _tum_result "${cands[0]}"; } ;;
    *) local pick pp
       pick="$(_tum_pick_multi "flip: pick a pane" "${cands[@]}")" || return 1
       [[ -n "$pick" ]] || return 1
       while IFS= read -r pp; do
         [[ -n "$pp" ]] || continue
         hostv="$(tum_state_get "$pp" host)"
         [[ -n "$hostv" ]] && _tum_flip_hide "$pp" || _tum_flip_show "$pp" "$host"
         _tum_result "$pp"
       done <<<"$pick" ;;
  esac
}

cmd_flip() {                               # cmd_flip [target...] [--picker] [--group] — multi-target flip (0.9.0)
  local -a targets=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help flip; return $? ;;
      -P|--picker)  _TUM_OPT_PICKER=1; shift ;;   # A3: set so _tum_flip_target honors it (leading or trailing)
      --group) _TUM_OPT_GROUP=1; shift ;;   # allow flipping a whole layout namespace (A2)
      --run|--) _tum_err "tum flip: --run is not accepted (use 'tum borrow --run <cmd>' to run a command)"; return 2 ;;
      --*) _tum_err "tum flip: unknown option: $1"; return 2 ;;
      *)         targets+=("$1"); shift ;;
    esac
  done
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: act on the explicit pane id
    local _op host hostv
    _op="$(_tum_pane_override)" || return $?
    host="$(tum_current_pane)"
    hostv="$(tum_state_get "$_op" host 2>/dev/null)"
    if [[ -n "$hostv" ]]; then _tum_flip_hide "$_op" || return 1; else _tum_flip_show "$_op" "$host" || return 1; fi
    _tum_result "$_op"; return 0
  fi
  local host; host="$(tum_current_pane)"
  if [[ ${#targets[@]} -eq 0 ]]; then
    if (( ${_TUM_OPT_PICKER:-0} )); then _tum_flip_picker "$host"; return $?; fi
    _tum_flip_one ""; return $?
  fi
  local t rc=0 r
  for t in "${targets[@]}"; do
    _tum_flip_target "$t" || r=$?
    [[ -n "${r:-}" ]] && rc=$r && r=""
  done
  return $rc
}
