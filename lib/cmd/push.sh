# lib/cmd/push.sh — the cmd_push command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tm_move()  { _tm move-pane -s "$1" -t "$2" -d; }                                  # move pane to dst

# ─── flip / hide / geometry (Phase 3) ─────────────────────────────────────────
tum_geom_capture() {                       # tum_geom_capture <pane> -> geom = WxH (current size)
  local pane="$1" g
  g="$(_tm display-message -p -t "$pane" '#{pane_width}x#{pane_height}')"
  tum_state_set "$pane" geometry "$g"
}

# ─── push / pop (Phase 4) — a LIFO stack independent of pool/owned (N4) ────────
_tum_push_next_seq() {                     # -> max(push) + 1 across all managed panes
  local max=0 v id line
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    v="${_TUM_REC[push]}"
    [[ "$v" =~ ^[0-9]+$ ]] && [[ "$v" -gt "$max" ]] && max="$v"
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  echo $((max+1))
}

cmd_push() {                               # cmd_push — detach tum_target onto the stack
  local pane seq
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: push the explicit pane id
    pane="$(_tum_pane_override)" || return $?
  else
    pane="$(tum_target "push: pick a pane")" || return 1
    [[ -z "$pane" ]] && return 1
  fi
  seq="$(_tum_push_next_seq)"
  tum_ensure_hidden
  tum_geom_capture "$pane"                 # record the shown size
  _tm_move "$pane" "$(tum_hidden_session):"
  tum_state_set "$pane" host ""            # detach (home untouched)
  tum_state_set "$pane" parkhost ""        # pushed panes don't carry a flip-host (issue A1)
  tum_state_set "$pane" push "$seq"        # onto the stack
  _tum_result "$pane"
}
