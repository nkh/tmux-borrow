# lib/cmd/move.sh — the cmd_move command: the movement/sizing primitive.
#
# Relocate an existing pane: stash it (--to-lot), show it beside a host (--to),
# break it to its own window (--to-window), or destroy it (--purge). A thin
# wrapper over the tested helpers tum_park / tum_unpark / break-pane / kill-pane,
# so it is the substrate the user-facing commands compose from:
#   hide   = move --from <target> --to-lot <stash> --keep
#   close  = move --from <target> --purge
#   pop    = move --from-lot <stack> --to-current --consume
#   break  = move --from <pane> --to-window <new> --consume
#   swap   = move (out->lot) + move (in->host, same place)
#   flip   = move (to-lot or to-host, by direction)
# Output is tty-aware via _tum_core_emit: the moved pane's id is printed when
# stdout is a pipe (a script, $()), and silent in an interactive terminal.

cmd_move() {                              # cmd_move --from <pane|tag> --to <host>|--to-lot <stash>|--to-window <win>|--purge [options]
  _tum_reset_overrides
  local from="" from_tag="" to="" to_lot="" to_window="" purge=0 consume=0
  local side="" size="" focus="" exact=0 to_set=0 lot_set=0 win_set=0
  local print_pane=0 quiet=0 json=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help move; return $? ;;
      --from)            [[ $# -ge 2 ]] || { _tum_err "tum move: --from needs a pane id"; return 2; }; from="$2"; shift 2 ;;
      --from-tag|--from-slot) [[ $# -ge 2 ]] || { _tum_err "tum move: $1 needs a tag"; return 2; }; from_tag="$2"; shift 2 ;;
      --from-current)    from=""; from_tag=""; shift ;;
      --to)              [[ $# -ge 2 ]] || { _tum_err "tum move: --to needs a host pane id"; return 2; }; to="$2"; to_set=1; shift 2 ;;
      --to-current)      to=""; to_set=1; shift ;;
      --to-lot|--lot)    [[ $# -ge 2 ]] || { _tum_err "tum move: $1 needs a stash name"; return 2; }; to_lot="$2"; lot_set=1; shift 2 ;;
      --to-window)       [[ $# -ge 2 ]] || { _tum_err "tum move: --to-window needs a window target"; return 2; }; to_window="$2"; win_set=1; shift 2 ;;
      --side|--position) [[ $# -ge 2 ]] || { _tum_err "tum move: $1 needs right|left|top|bottom"; return 2; }; side="$2"; shift 2 ;;
      --size)            [[ $# -ge 2 ]] || { _tum_err "tum move: --size needs WxH|W%xH%|N"; return 2; }; size="$2"; shift 2 ;;
      --keep)            consume=0; shift ;;                 # round-trip safe (default): source stays managed
      --consume)         consume=1; shift ;;                 # one-way: clear the source's binding after the move
      --purge)           purge=1; shift ;;                   # destroy the pane (kill-pane) instead of relocating
      --capture-geometry) shift ;;                           # record side+size on the way out (tum_park already does)
      --focus)           focus=1; shift ;;
      --no-focus)        focus=0; shift ;;
      --exact)           exact=1; shift ;;                   # reject ambiguous source matches instead of guessing
      --print-pane-id)   print_pane=1; shift ;;
      --json)            json=1; shift ;;
      --quiet)           quiet=1; shift ;;
      -P|--picker)       _TUM_OPT_PICKER=1; shift ;;
      -*)                _tum_err "tum move: unknown option: $1"; return 2 ;;
      *)                 [[ -z "$from" ]] && { from="$1"; shift; } || { _tum_err "tum move: unexpected argument: $1"; return 2; } ;;
    esac
  done
  # resolve the source pane (--from <id>, --from-tag <tag>, --pane global, or context-aware)
  local pane
  pane="$(_tum_move_source "$from" "$from_tag" "$exact")" || return $?
  # tty-aware emit flags (OR'd with any leading-global --json so `tum --json move` works)
  local _TUM_OPT_PRINT_PANE=$(( ${_TUM_OPT_PRINT_PANE:-0} | print_pane ))
  local _TUM_OPT_QUIET=$(( ${_TUM_OPT_QUIET:-0} | quiet ))
  local _TUM_OPT_JSON=$(( ${_TUM_OPT_JSON:-0} | json ))
  # ── dispatch on destination/lifecycle ──────────────────────────────────────
  if (( purge )); then
    _tm kill-pane -t "$pane" 2>/dev/null || { _tum_err "tum move: could not kill pane $pane"; return 1; }
    _tum_core_emit "$pane"; return 0
  fi
  if (( win_set )); then
    _tm break-pane -t "$pane" -s "$to_window" 2>/dev/null \
      || { _tum_err "tum move: could not break pane $pane to $to_window"; return 1; }
    (( consume )) && tum_state_wipe "$pane"    # --consume: unmanage (matches `tum break`)
    _tum_core_emit "$pane"; return 0
  fi
  if (( lot_set )); then
    tum_ensure_session "$to_lot" || { _tum_err "tum move: cannot create stash '$to_lot'"; return 1; }
    tum_state_set "$pane" session "$to_lot"
    tum_park "$pane" || return 1
    _tum_core_emit "$pane"; return 0
  fi
  if (( to_set )); then
    local host="$to"; [[ -n "$host" ]] || host="$(tum_current_pane)"
    [[ -n "$side" ]] && tum_state_set "$pane" position "$side"   # override the sticky rejoin side
    tum_unpark "$pane" "$host" || { _tum_err "tum move: could not move $pane beside $host"; return 1; }
    [[ -n "$size" ]] && _tum_apply_size "$pane" "$size"
    [[ "$focus" == "1" ]] && { _tm select-pane -t "$pane" 2>/dev/null || true; }
    _tum_core_emit "$pane"; return 0
  fi
  # no explicit destination: --session <name> means "stash into that lot"
  if [[ -n "${_TUM_OPT_SESSION:-}" ]]; then
    tum_ensure_session "$_TUM_OPT_SESSION" || { _tum_err "tum move: cannot create stash '$_TUM_OPT_SESSION'"; return 1; }
    tum_state_set "$pane" session "$_TUM_OPT_SESSION"
    tum_park "$pane" || return 1
    _tum_core_emit "$pane"; return 0
  fi
  _tum_err "tum move: needs a destination (--to <host>, --to-lot <stash>, --to-window <win>, or --purge)"
  return 2
}

# _tum_move_source <from> <from_tag> <exact> -> pane id on stdout (rc 1/2 on none/bad).
#   --pane / --pane-id global override (validated, managed) wins;
#   else an explicit --from <pane-id> (any pane, not required managed);
#   else --from-tag <tag> (exact @tum-slot or @tum-util; picker if several and
#   not --exact);
#   else context-aware (focused managed pane, else the host's single shown).
_tum_move_source() {
  local from="$1" from_tag="$2" exact="$3" p
  p="$(_tum_pane_override)"; local prc=$?
  case "$prc" in 0) printf '%s\n' "$p"; return 0 ;; 2) return 2 ;; esac
  if [[ -n "$from" ]]; then
    _tm display-message -p -t "$from" '#{pane_id}' >/dev/null 2>&1 \
      || { _tum_err "tum move: source pane $from does not exist"; return 2; }
    printf '%s\n' "$from"; return 0
  fi
  if [[ -n "$from_tag" ]]; then
    local tag="$from_tag" line id matches=()
    local -A _TUM_REC=()
    while IFS= read -r line; do
      _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
      [[ -n "${_TUM_REC[util]}" ]] || continue
      { [[ "${_TUM_REC[slot]}" == "$tag" ]] || [[ "${_TUM_REC[util]}" == "$tag" ]]; } && matches+=("$id")
    done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
    case "${#matches[@]}" in
      0) _tum_err "tum move: no pane tagged '$tag'"; return 1 ;;
      1) printf '%s\n' "${matches[0]}"; return 0 ;;
      *) (( exact )) && { _tum_err "tum move: tag '$tag' matches ${#matches[@]} panes — use --from <pane-id>"; return 1; }
         local pick; pick="$(_tum_pick "move: pick a pane" "${matches[@]}")" || return 1
         printf '%s\n' "$pick"; return 0 ;;
    esac
  fi
  local focused; focused="$(tum_current_pane)"
  if tum_state_has_prefix "$focused"; then printf '%s\n' "$focused"; return 0; fi
  local host="$focused" line id hostv matches=()
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"
    [[ "$hostv" == "$host" ]] && matches+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#matches[@]}" in
    0) _tum_err "tum move: no source pane (use --from <pane-id> or --from-tag <tag>)"; return 1 ;;
    1) printf '%s\n' "${matches[0]}"; return 0 ;;
    *) (( exact )) && { _tum_err "tum move: several candidates — use --from <pane-id> or --from-tag <tag>"; return 1; }
       local pick; pick="$(_tum_pick "move: pick a pane" "${matches[@]}")" || return 1
       printf '%s\n' "$pick"; return 0 ;;
  esac
}
