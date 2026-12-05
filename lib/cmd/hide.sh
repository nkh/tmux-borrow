# lib/cmd/hide.sh — the cmd_hide command: stash a shown pane (inverse of borrow).
#
# `tum hide <target>` parks a shown managed pane into its stash, capturing its
# geometry and side, without destroying it. It is the clean, scriptable inverse
# of `tum borrow`: borrow brings a utility beside a host (create + show), hide
# moves it back to the stash. At the primitive level it is
#   tum move --from <target> --to-lot <stash> --keep --capture-geometry --no-focus
# Idempotent (ensure-hidden): a pane already stashed is a no-op, mirroring how
# `tum complete` is ensure-visible. `tum flip` stays the interactive toggle;
# `tum hide` / `tum borrow` are the explicit park/show pair scripts compose from.
# Output is tty-aware via _tum_core_emit: the pane id is printed when stdout is
# a pipe and silent in an interactive terminal.

cmd_hide() {                              # cmd_hide [target|--from <id>|--from-tag <tag>] [--lot <stash>] [options]
  _tum_reset_overrides
  local target="" lot="" print_pane=0 quiet=0 json=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help hide; return $? ;;
      --lot|--to-lot)   [[ $# -ge 2 ]] || { _tum_err "tum hide: $1 needs a stash name"; return 2; }; lot="$2"; shift 2 ;;
      --from)           [[ $# -ge 2 ]] || { _tum_err "tum hide: --from needs a pane id"; return 2; }; target="$2"; shift 2 ;;
      --from-tag|--tag) [[ $# -ge 2 ]] || { _tum_err "tum hide: $1 needs a tag"; return 2; }; target="tag:$2"; shift 2 ;;
      --print-pane-id)  print_pane=1; shift ;;
      --json)           json=1; shift ;;
      --quiet)          quiet=1; shift ;;
      --keep)           shift ;;            # default behavior; accepted for parity with move
      --no-focus)       shift ;;            # hide never focuses; accepted for parity
      -P|--picker)      _TUM_OPT_PICKER=1; shift ;;
      -*)               _tum_err "tum hide: unknown option: $1"; return 2 ;;
      *)                target="$1"; shift ;;
    esac
  done
  local pane
  pane="$(_tum_hide_resolve "$target")" || return $?
  local _TUM_OPT_PRINT_PANE=$(( ${_TUM_OPT_PRINT_PANE:-0} | print_pane ))
  local _TUM_OPT_QUIET=$(( ${_TUM_OPT_QUIET:-0} | quiet ))
  local _TUM_OPT_JSON=$(( ${_TUM_OPT_JSON:-0} | json ))
  # idempotent: already stashed (no @tum-host) -> no-op, just emit the id
  local hostv; hostv="$(tum_state_get "$pane" host 2>/dev/null)" || true
  if [[ -z "$hostv" ]]; then _tum_core_emit "$pane"; return 0; fi
  # park into the chosen stash (set @tum-session first if a specific lot was given)
  if [[ -n "$lot" ]]; then
    tum_ensure_session "$lot" || { _tum_err "tum hide: cannot create stash '$lot'"; return 1; }
    tum_state_set "$pane" session "$lot"
  elif [[ -n "${_TUM_OPT_SESSION:-}" ]]; then
    tum_ensure_session "$_TUM_OPT_SESSION" || { _tum_err "tum hide: cannot create stash '$_TUM_OPT_SESSION'"; return 1; }
    tum_state_set "$pane" session "$_TUM_OPT_SESSION"
  fi
  tum_park "$pane" || return 1
  _tum_core_emit "$pane"
}

# _tum_hide_resolve <target> -> pane id (rc 1 + msg if none, rc 2 if bad).
#   --pane / --pane-id global override (validated, managed) wins;
#   else a pane id (%N); else "tag:<tag>" / a bare tag (exact @tum-slot or
#   @tum-util, picker if several); else context-aware (focused managed pane,
#   else the host's single shown managed pane).
_tum_hide_resolve() {
  local t="$1" p
  p="$(_tum_pane_override)"; local prc=$?
  case "$prc" in 0) printf '%s\n' "$p"; return 0 ;; 2) return 2 ;; esac
  if [[ -z "$t" ]]; then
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
      0) _tum_err "tum hide: nothing shown to stash (use 'tum hide <tag>' or '--pane-id %N')"; return 1 ;;
      1) printf '%s\n' "${matches[0]}"; return 0 ;;
      *) _tum_err "tum hide: several panes shown — pick one with 'tum hide <tag>' or '--pane-id %N'"; return 1 ;;
    esac
  fi
  if [[ "$t" == %* ]]; then
    _tm display-message -p -t "$t" '#{pane_id}' >/dev/null 2>&1 \
      || { _tum_err "tum hide: pane $t does not exist"; return 2; }
    tum_state_has_prefix "$t" || { _tum_err "tum hide: $t is not a tum-managed pane"; return 2; }
    printf '%s\n' "$t"; return 0
  fi
  local tag="${t#tag:}" line id matches=()
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    { [[ "${_TUM_REC[slot]}" == "$tag" ]] || [[ "${_TUM_REC[util]}" == "$tag" ]]; } && matches+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#matches[@]}" in
    0) _tum_err "tum hide: no pane tagged '$tag'"; return 1 ;;
    1) printf '%s\n' "${matches[0]}"; return 0 ;;
    *) local pick; pick="$(_tum_pick "hide: pick a pane" "${matches[@]}")" || return 1
       printf '%s\n' "$pick"; return 0 ;;
  esac
}
