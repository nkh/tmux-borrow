# lib/cmd/break.sh — the cmd_break command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_break() {                            # cmd_break — promote the shown borrowed pane to a standalone window
  local pane sess win
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: break the explicit pane id
    pane="$(_tum_pane_override)" || return $?
  else
    pane="$(tum_target "break: pick a pane" 2>/dev/null)"
    if [[ -z "$pane" ]]; then
      return 1
    fi
  fi
  sess="$(tum_state_get "$pane" session 2>/dev/null)"
  if [[ "$sess" == tum-toggle-* ]]; then
    # toggle utility -> move to the default session; it becomes a regular
    # borrowed utility (stays shown, but parks in the default lot when hidden).
    tum_state_set "$pane" session "$(tum_hidden_session)"
    _tum_result "$pane"
    return 0
  fi
  win="$(_tm break-pane -s "$pane" -P -F '#{window_id}' 2>/dev/null)" \
    || { _tum_err "tum break: break-pane failed"; return 1; }
  tum_state_wipe "$pane"                  # no longer managed; it is a plain window now
  printf '%s\n' "$win"
}