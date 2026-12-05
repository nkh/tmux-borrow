# lib/cmd/pop.sh — the cmd_pop command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_pop() {                                # cmd_pop — attach the highest-push pane to the current host
  local best=0 bestpane="" v id line
  local -A _TUM_REC=()
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: pop the explicit pane id off the stack
    local _op _pv host
    _op="$(_tum_pane_override)" || return $?
    _pv="$(tum_state_get "$_op" push 2>/dev/null)"
    [[ "$_pv" =~ ^[0-9]+$ ]] || { _tum_err "tum pop: --pane $_op is not on the push stack"; return 1; }
    host="$(tum_current_pane)"
    _tm join-pane -h -s "$_op" -t "$host" -d
    tum_state_set "$_op" host "$host"
    tum_state_set "$_op" push ""
    tum_geom_restore "$_op"
    _tum_result "$_op"; return 0
  fi
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    v="${_TUM_REC[push]}"
    [[ "$v" =~ ^[0-9]+$ ]] && [[ "$v" -gt "$best" ]] && { best="$v"; bestpane="$id"; }
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  [[ -z "$bestpane" ]] && return 1
  local host; host="$(tum_current_pane)"
  _tm join-pane -h -s "$bestpane" -t "$host" -d
  tum_state_set "$bestpane" host "$host"
  tum_state_set "$bestpane" push ""        # consume it off the stack
  tum_geom_restore "$bestpane"
  _tum_result "$bestpane"
}