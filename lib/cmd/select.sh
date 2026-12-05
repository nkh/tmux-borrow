# lib/cmd/select.sh — the cmd_select command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tum_select_focus() {                       # _tum_select_focus <pane> -> switch the client to <pane>'s window+pane
  local p="$1" w
  w="$(_tm display-message -p -t "$p" '#{window_id}' 2>/dev/null)"
  [[ -n "$w" ]] && _tm select-window -t "$w" 2>/dev/null
  _tm select-pane -t "$p" 2>/dev/null
  _tum_result "$p"
}

cmd_select() {                              # cmd_select [slot|regex] [--picker] — switch focus to a pane (FEAT-1)
  # `tum select` switches the client's focus to a managed pane. <slot> (a number)
  # is the tum slot (the Slot column in `tum ls`) — exact match, all sessions. A
  # non-number arg is a regex on the utility full name (ns:util or util); one
  # match selects, several open a picker, none errors. No arg / --picker opens a
  # picker over every managed pane in the CURRENT window (tmux pane-cycling is
  # per-window). select is not layout-scoped: slot/regex span all sessions.
  local picker=0 arg="" visible=0 show=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help select; return $? ;;
      -P|--picker) picker=1; shift ;;
      --visible-only) visible=1; shift ;;          # #12: filter to shown utilities (host live, not pushed)
      --show) show=1; shift ;;                      # #12: switch to the target's window (inherent in focus)
      --*) _tum_err "tum select: unknown option: $1"; return 2 ;;
      *) arg="$1"; shift ;;
    esac
  done
  local host win allhost=""; host="$(tum_current_pane)"
  win="$(_tm display-message -p -t "$host" '#{window_id}' 2>/dev/null)"
  (( visible )) && allhost="$(_tm list-panes -a -F '#{pane_id}')"
  if [[ -n "$arg" ]]; then
    # <slot> (all digits -> exact @tum-slot) OR <regex> on the utility full name.
    local -a hits=() line id slotv utilv layv ns name
    local -A _TUM_REC=()
    if [[ "$arg" =~ ^[0-9]+$ ]]; then
      while IFS=$'\t' read -r line; do
        _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
        [[ -n "${_TUM_REC[util]}" ]] || continue
        [[ "${_TUM_REC[slot]}" == "$arg" ]] || continue
        (( visible )) && { [[ -z "${_TUM_REC[push]}" && -n "${_TUM_REC[host]}" ]] && grep -qx "${_TUM_REC[host]}" <<<"$allhost" || continue; }
        hits+=("$id")
      done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
    else
      while IFS=$'\t' read -r line; do
        _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
        utilv="${_TUM_REC[util]}"; layv="${_TUM_REC[layout]}"
        [[ -n "$utilv" ]] || continue
        ns="${layv%%:*}"; if [[ -n "$ns" ]]; then name="$ns:$utilv"; else name="$utilv"; fi
        [[ "$name" =~ $arg ]] || continue
        (( visible )) && { [[ -z "${_TUM_REC[push]}" && -n "${_TUM_REC[host]}" ]] && grep -qx "${_TUM_REC[host]}" <<<"$allhost" || continue; }
        hits+=("$id")
      done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
    fi
    case "${#hits[@]}" in
      0) _tum_err "tum select: no pane matches '$arg'"; return 1 ;;
      1) _tum_select_focus "${hits[0]}"; return 0 ;;
      *) local pick
         pick="$(_tum_pick_multi "select: pick a pane" "${hits[@]}")" || return 1
         [[ -n "$pick" ]] || return 1
         _tum_select_focus "$(head -1 <<<"$pick")"; return 0 ;;
    esac
  fi
  # no arg OR --picker: a picker over managed panes. By default CURRENT window
  # only (tmux pane-cycling is per-window). With --visible-only (#12) the picker
  # spans ALL sessions, filtered to shown utilities (host live, not pushed).
  (( picker )) || local TUM_IN_POPUP=1
  local -a cands=() line id _w
  local -A _TUM_REC=()
  while IFS=$'\t' read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    if (( visible )); then
      { [[ -z "${_TUM_REC[push]}" && -n "${_TUM_REC[host]}" ]] && grep -qx "${_TUM_REC[host]}" <<<"$allhost"; } || continue
    else
      _w="$(_tm display-message -p -t "$id" '#{window_id}' 2>/dev/null)"
      [[ "$_w" == "$win" ]] || continue
    fi
    cands+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#cands[@]}" in
    0) _tum_err "$([[ $visible -eq 1 ]] && printf 'tum select: no visible panes to select' || printf 'tum select: no panes to select in this window')"; return 1 ;;
    1) _tum_select_focus "${cands[0]}"; return 0 ;;
    *) local pick
       pick="$(_tum_pick_multi "select: pick a pane" "${cands[@]}")" || return 1
       [[ -n "$pick" ]] || return 1
       _tum_select_focus "$(head -1 <<<"$pick")"; return 0 ;;
  esac
}
