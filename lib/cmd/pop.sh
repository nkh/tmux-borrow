# lib/cmd/pop.sh — the cmd_pop command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history,
# except the geometry rework: pops now join via tum_unpark's sized-join
# path (join-pane -l at the policy-chosen size, anchor-targeted, floor
# clamped) instead of a plain join + post-hoc hard resize.

# _tum_pop_join <pane> <host> — the shared show path for both pop branches:
# policy-resolved sized join (restore if the window is unchanged, plain 50/50
# if it changed), host stamped, push consumed, lot reaped if empty.
_tum_pop_join() {
  local pane="$1" host="$2"
  tum_state_set "$pane" host "$host"
  tum_state_set "$pane" push ""        # consume it off the stack
  tum_unpark "$pane" "$host"           # sized join + clamps + lot reap
}

cmd_pop() {                                # cmd_pop — attach the highest-push pane to the current host
  local best=0 bestpane="" v id line
  local -A _TUM_REC=()
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: pop the explicit pane id off the stack
    local _op _pv host
    _op="$(_tum_pane_override)" || return $?
    _pv="$(tum_state_get "$_op" push 2>/dev/null)"
    [[ "$_pv" =~ ^[0-9]+$ ]] || { _tum_err "tum pop: --pane $_op is not on the push stack"; return 1; }
    host="$(tum_current_pane)"
    tum_state_set "$_op" push ""        # off the stack BEFORE unpark (unpark expects a hidden pane)
    tum_unpark "$_op" "$host" || { _tm join-pane -h -s "$_op" -t "$host" -d 2>/dev/null || return 1; tum_state_set "$_op" host "$host"; }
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
  _tum_pop_join "$bestpane" "$host"
  _tum_result "$bestpane"
}
