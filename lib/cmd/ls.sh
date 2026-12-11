# lib/cmd/ls.sh — the cmd_ls command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

# _tum_color_mode_on <mode> -> 0 if color is on for that mode, 1 otherwise.
# mode is always|auto|never (issue 5 tri-state). auto = tty stdout + no NO_COLOR.
_tum_color_mode_on() {
  case "$1" in
    always) return 0 ;;
    never)  return 1 ;;
    *)      [[ -z "${NO_COLOR:-}" ]] && [[ -t 1 ]] && return 0; return 1 ;;
  esac
}

# _tum_state_code <state> -> the ANSI code for that state word (empty if none).
_tum_state_code() {
  case "$1" in
    shown)  printf '%s' "$_tum_c_green" ;;
    hidden) printf '%s' "$_tum_c_yellow" ;;
    orphan) printf '%s' "$_tum_c_red" ;;
    pushed) printf '%s' "$_tum_c_cyan" ;;
    *)      printf '' ;;
  esac
}

# _tum_ls_row_from_rec <allhost> -> one tab-delimited `tum ls` row for the pane
# in the current _TUM_REC (set by _tum_scan_record). PICK-2: the ONE formatter
# `tum ls` and every picker call, so the picker items and the ls table can never
# drift apart. Fields: util layout host home type slot geom age pane state.
# (Session is added by cmd_ls only when >1 session exists; pickers omit it.)
_tum_ls_row_from_rec() {
  local allhost="$1"
  local utilv hostv homev slotv geomv layv pushv sessv state typev _st _age id
  utilv="${_TUM_REC[util]}"; hostv="${_TUM_REC[host]}"; homev="${_TUM_REC[home]}"
  slotv="${_TUM_REC[slot]}"; geomv="${_TUM_REC[geometry]}"; layv="${_TUM_REC[layout]}"
  pushv="${_TUM_REC[push]}"; sessv="${_TUM_REC[session]}"; id="${_TUM_REC[pane]}"
  state="$(_tum_state_label "$hostv" "$pushv" "$allhost")"
  if [[ "${_TUM_REC[exit]}" == keep || "${_TUM_REC[exit]}" == keep:failed ]]; then
    [[ "$(_tm display-message -p -t "$id" '#{pane_dead}' 2>/dev/null)" == "1" ]] && state="dead"
  fi
  typev="pool"; [[ -n "$homev" ]] && typev="owned"
  _st="$(_tm display-message -p -t "$id" '#{@tum-start}' 2>/dev/null)"
  if [[ "$_st" =~ ^[0-9]+$ ]]; then _age="$(tum_fmt_age "$(( $(date +%s) - _st ))")"; else _age="-"; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "${utilv:--}" "${layv:--}" "${hostv:--}" "${homev:--}" "$typev" "${slotv:--}" "${geomv:--}" "$_age" "$id" "$state"
}

_tum_ls_popup() {                           # _tum_ls_popup — render stdin in a sized tmux popup (stdout if no client)
  # Uses `cat; read -n1 -s` (show content, wait for any key) instead of a pager:
  # `less` left a "pager done" / "(END)" message leaking into the pane after the
  # popup closed. A single keypress dismisses cleanly with no status noise.
  local content clients tmp sz W H
  content="$(cat)"
  clients="$(_tm list-clients -F '#{client_name}' 2>/dev/null)"
  if [[ -z "$clients" ]]; then              # headless (test socket, no attached client) -> stdout
    printf '%s\n' "$content"; return 0
  fi
  tmp="$(mktemp)"
  printf '%s\n' "$content" > "$tmp"
  sz="$(_tum_popup_size)"; W="${sz%%x*}"; H="${sz#*x}"
  # FEAT-2: pass W/H as-is — cells (100x40) and percent (80%x60%) both work.
  _tm display-popup -E -w "$W" -h "$H" "cat '$tmp'; printf '\\n-- press any key to dismiss --'; read -n1 -s 2>/dev/null; rm -f '$tmp'" 2>/dev/null \
    || { printf '%s\n' "$content"; rm -f "$tmp"; }
}

# _tum_ls_cmd_for <pid> <pane> -> the running command + args, from /proc/<pid>/cmdline.
# tmux launches the utility directly (no shell wrapper), so pane_pid is the
# utility's own pid and /proc/<pid>/cmdline is its full argv (NUL-separated ->
# joined with spaces). Falls back to #{pane_current_command} (name only) when
# /proc is unreadable (dead pane, non-Linux). Used by `tum ls --full`.
_tum_ls_cmd_for() {
  local pid="$1" pane="$2"
  if [[ -n "$pid" && -r "/proc/$pid/cmdline" ]]; then
    tr '\0' ' ' < "/proc/$pid/cmdline" | sed 's/ $//'
  else
    _tm display-message -p -t "$pane" '#{pane_current_command}' 2>/dev/null
  fi
}

cmd_ls() {                                 # cmd_ls [--color[=mode]] [--popup|-p] [--status] [REGEX...] — list every utility pane
  _tum_cleanup_toggle_sessions             # cheap hook: reap dead-host toggle lots (Step 19)
  local id line utilv hostv homev slotv geomv layv pushv sessv state typev allhost agev panev tagsv pidv cmdv tag_filter="" full_mode=0
  local -A _TUM_REC=()
  local popup=0 status_mode=0 color_mode="${_TUM_OPT_COLOR:-auto}"
  local -a regexes=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help ls; return $? ;;
      --color)  color_mode=always; shift ;;           # issue 5: tri-state
      --color=*) color_mode="${1#--color=}"; shift ;; # always|auto|never
      --popup|-p) popup=1; shift ;;   # COMP-2: -u removed (it duplicated -p)
      --status) status_mode=1; shift ;;   # COMP-2: parity with perl (compact glyph view)
      --full)  full_mode=1; shift ;;   # show Pid + Command (process pid + /proc/<pid>/cmdline)
      --tag) [[ $# -ge 2 ]] || { _tum_err "tum ls: --tag needs a label"; return 2; }; tag_filter="$2"; shift 2 ;;   # #30: filter by tags:
      -*) _tum_err "tum ls: unknown option: $1"; return 2 ;;
      *) regexes+=("$1"); shift ;;   # COMP-2: positional regexes (OR-ed against util/layout)
    esac
  done
  # _TUM_OPT_COLOR (the global --color) also enables coloring; cmd_ls's own
  # --color overrides it for this invocation (issue 5 tri-state).
  local use_color=0; _tum_color_mode_on "$color_mode" && use_color=1
  # terminal width: COLUMNS env, else `tput cols`, else 80. Computed once here
  # (not in the piped _tum_ls_table subshell) so a caller's COLUMNS reaches it.
  local termw="${COLUMNS:-}"
  [[ -n "$termw" ]] || termw="$(tput cols 2>/dev/null)" || termw=80
  local code state_out
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  # gather rows first so we can decide whether the Session column is needed
  local -a rows=(); local sessions=""
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    # COMP-2: regex positional args — list only rows whose util OR layout matches
    # any regex (OR-ed). No regex => today's full listing.
    if (( ${#regexes[@]} )); then
      local _u="${_TUM_REC[util]}" _l="${_TUM_REC[layout]}" _m=0 _r
      for _r in "${regexes[@]}"; do [[ "$_u" =~ $_r || "$_l" =~ $_r ]] && { _m=1; break; }; done
      (( _m )) || continue
    fi
    # #30: tags — look up the utility's def for its `tags:` labels; filter by --tag.
    tagsv="$(_tum_util_tags "${_TUM_REC[util]}")"
    if [[ -n "$tag_filter" ]]; then
      _tum_tags_has "$tagsv" "$tag_filter" || continue
    fi
    sessv="${_TUM_REC[session]}"
    [[ -n "$sessv" ]] || sessv="$(tum_hidden_session)"
    sessions+="$sessv"$'\n'
    # PICK-2: the row comes from the ONE shared formatter (also used by every
    # picker), with the session and tags appended for the conditional columns.
    rows+=("$(_tum_ls_row_from_rec "$allhost")"$'\t'"$sessv"$'\t'"$tagsv")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")

  # COMP-2: --status — compact glyph view (parity with perl). One line per pane:
  # "<glyph> <util> <state>". No table, no popup.
  if (( status_mode )); then
    local -A _GLY=([shown]="§" [hidden]="÷" [pushed]="↧" [orphan]="!§" [dead]="†")
    local _row _st _g _code _stout
    for _row in "${rows[@]}"; do
      IFS=$'\t' read -r utilv _ _ _ _ _ _ _ _ _st _ <<<"$_row"
      _g="${_GLY[$_st]:-?}"
      _code="$(_tum_state_code "$_st")"
      if (( use_color )) && [[ -n "$_code" ]]; then _stout="${_code}${_st}${_TUM_COL_RESET}"; else _stout="$_st"; fi
      printf '%s %-14s %s\n' "$_g" "$utilv" "$_stout"
    done
    return 0
  fi

  # Session column shown only when more than one distinct session is present
  local sess_col=0
  local ndistinct; ndistinct="$(printf '%s' "$sessions" | sort -u | grep -c .)"
  (( ndistinct > 1 )) && sess_col=1
  # #30: Tags column shown when any row carries tags, or when --tag filters.
  local tags_col=0 row tv
  if [[ -n "$tag_filter" ]]; then tags_col=1
  else for row in "${rows[@]}"; do
    IFS=$'\t' read -r _ _ _ _ _ _ _ _ _ _ _ tv <<<"$row"
    [[ -n "$tv" ]] && { tags_col=1; break; }
  done; fi

  # build display rows in column order (Session moved to position 2 when shown);
  # state stays last among the fixed columns, Tags (when shown) is the final
  # column. State is colored — its ANSI bytes only over-count its own padding.
  local -a drows=()
  local code state_out
  for row in "${rows[@]}"; do
    IFS=$'\t' read -r utilv layv hostv homev typev slotv geomv agev panev state sessv tagsv <<<"$row"
    code="$(_tum_state_code "$state")"
    if (( use_color )) && [[ -n "$code" ]]; then state_out="${code}${state}${_TUM_COL_RESET}"; else state_out="$state"; fi
    # Pid (always shown) + Command (only with --full): fetched per-row from the
    # pane itself, so the shared ls_row formatter + pickers stay untouched.
    pidv="$(_tm display-message -p -t "$panev" '#{pane_pid}' 2>/dev/null)"
    cmdv=""; (( full_mode )) && cmdv="$(_tum_ls_cmd_for "$pidv" "$panev")"
    local _d="$utilv"
    (( sess_col )) && _d+=$'\t'"$sessv"
    _d+=$'\t'"$layv"$'\t'"$hostv"$'\t'"$homev"$'\t'"$typev"$'\t'"$slotv"$'\t'"$geomv"$'\t'"$agev"$'\t'"$panev"$'\t'"${pidv:--}"$'\t'"$state_out"
    (( tags_col )) && _d+=$'\t'"$tagsv"
    (( full_mode )) && _d+=$'\t'"${cmdv:--}"
    drows+=("$_d")
  done
  # nothing managed -> silent (Unix-style: empty output, rc 0). --verbose adds
  # the "(no managed panes)" notice. (issue 12 / Part 2 reversed: silence.)
  if [[ ${#rows[@]} -eq 0 ]]; then
    (( ${_TUM_OPT_VERBOSE:-0} )) && echo "(no managed panes)"
    return 0
  fi
  local -a hdrs=(Utility)
  (( sess_col )) && hdrs+=(Session)
  hdrs+=(Layout Host Home Type Slot Geom Age Pane Pid State)
  (( tags_col )) && hdrs+=(Tags)
  (( full_mode )) && hdrs+=(Command)
  if (( popup )); then
    printf '%s\n' "${drows[@]}" | _tum_ls_table 0 "$termw" "${hdrs[@]}" | _tum_ls_popup
  else
    printf '%s\n' "${drows[@]}" | _tum_ls_table 1 "$termw" "${hdrs[@]}"
  fi
}
