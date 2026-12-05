# lib/cmd/query.sh — the cmd_query command: the read primitive.
#
# List managed panes with structured, pipe-friendly output, reusing the same
# scan as `tum ls`. Default output is a human table in a terminal and TSV when
# piped; --json emits an array of objects. Filters: --state, --session, --tag,
# --layout, --host, --visible-only. The pane id is always a column, so a
# pipeline can capture it: `tum query --tag logs --fields pane_id | cut -f1`.
# --print-pane-id emits just the pane ids (tty-aware: silent interactive,
# printed when piped). query never mutates state — it is the read half of the
# read/write split (write = move/create; read = query).

# ─── ls / check (Phase 4) ─────────────────────────────────────────────────────
_tum_state_label() {                       # _tum_state_label <hostv> <pushv> <allhost-list> -> state word
  local hostv="$1" pushv="$2" allhost="$3"
  if [[ -n "$pushv" ]]; then printf 'pushed\n'
  elif [[ -z "$hostv" ]]; then printf 'hidden\n'
  elif grep -qx "$hostv" <<<"$allhost"; then printf 'shown\n'
  else printf 'orphan\n'; fi
}

cmd_query() {                            # cmd_query [--state s] [--session s] [--tag t] [--layout ns] [--host id] [--visible-only] [--tsv|--json|--table] [--fields a,b,...]
  _tum_reset_overrides
  _tum_cleanup_toggle_sessions
  local state_filter="" tag_filter="" layout_filter="" host_filter="" visible=0
  local fmt="" fields="" print_pane=0 quiet=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help query; return $? ;;
      --state)        [[ $# -ge 2 ]] || { _tum_err "tum query: --state needs shown|hidden|orphan|pushed"; return 2; }; state_filter="$2"; shift 2 ;;
      --tag)          [[ $# -ge 2 ]] || { _tum_err "tum query: --tag needs a label"; return 2; }; tag_filter="$2"; shift 2 ;;
      --layout)       [[ $# -ge 2 ]] || { _tum_err "tum query: --layout needs a namespace"; return 2; }; layout_filter="$2"; shift 2 ;;
      --host)         [[ $# -ge 2 ]] || { _tum_err "tum query: --host needs a pane id"; return 2; }; host_filter="$2"; shift 2 ;;
      --visible-only) visible=1; shift ;;
      --fields)       [[ $# -ge 2 ]] || { _tum_err "tum query: --fields needs a list"; return 2; }; fields="$2"; shift 2 ;;
      --tsv)          fmt=tsv; shift ;;
      --json)         fmt=json; shift ;;
      --table)        fmt=table; shift ;;
      --print-pane-id) print_pane=1; shift ;;
      --quiet)        quiet=1; shift ;;
      -*)             _tum_err "tum query: unknown option: $1"; return 2 ;;
      *)              _tum_err "tum query: unexpected argument: $1 (use a filter like --tag)"; return 2 ;;
    esac
  done
  # --session is the global one (a read-only filter here, not ensured): the
  # dispatcher accepts it for query and sets _TUM_OPT_SESSION without creating.
  local sess_filter="${_TUM_OPT_SESSION:-}"
  # default format: a table in a terminal, TSV when piped (so `tum query | ...` works)
  [[ -n "$fmt" ]] || { if [[ -t 1 ]]; then fmt=table; else fmt=tsv; fi; }
  # column set (order matters for tsv/table; json keys match)
  local -a COLS=(pane_id util layout host home type slot geom state session)
  # --fields: project a subset (comma-separated, matched case-insensitively)
  local -a FCOLS=()
  if [[ -n "$fields" ]]; then
    local _c _f _hit
    IFS=',' read -ra _f <<<"$fields"
    for _c in "${COLS[@]}"; do
      for _hit in "${_f[@]}"; do [[ "$_c" == "${_hit,,}" ]] && FCOLS+=("$_c"); done
    done
    (( ${#FCOLS[@]} )) || FCOLS=("${COLS[@]}")
  else
    FCOLS=("${COLS[@]}")
  fi
  # gather rows
  local allhost line id utilv hostv homev slotv geomv layv pushv sessv state typev
  local -A _TUM_REC=()
  local -a rows=()
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    utilv="${_TUM_REC[util]}"; hostv="${_TUM_REC[host]}"; homev="${_TUM_REC[home]}"
    slotv="${_TUM_REC[slot]}"; geomv="${_TUM_REC[geometry]}"; layv="${_TUM_REC[layout]}"
    pushv="${_TUM_REC[push]}"; sessv="${_TUM_REC[session]}"
    [[ -n "$sessv" ]] || sessv="$(tum_hidden_session)"
    state="$(_tum_state_label "$hostv" "$pushv" "$allhost")"
    typev="pool"; [[ -n "$homev" ]] && typev="owned"
    # filters
    [[ -n "$state_filter" && "$state" != "$state_filter" ]] && continue
    [[ -n "$sess_filter" && "$sessv" != "$sess_filter" ]] && continue
    [[ -n "$layout_filter" && "$layv" != "$layout_filter" ]] && continue
    [[ -n "$host_filter" && "$hostv" != "$host_filter" ]] && continue
    (( visible )) && [[ "$state" != "shown" ]] && continue
    if [[ -n "$tag_filter" ]]; then
      local _tv; _tv="$(_tum_util_tags "$utilv")"
      _tum_tags_has "$_tv" "$tag_filter" || continue
    fi
    # one tab-separated row, in COLS order (pane_id first)
    rows+=("$id"$'\t'"$utilv"$'\t'"$layv"$'\t'"$hostv"$'\t'"$homev"$'\t'"$typev"$'\t'"$slotv"$'\t'"$geomv"$'\t'"$state"$'\t'"$sessv")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")

  # --print-pane-id: just the pane ids, tty-aware (silent interactive, piped prints)
  if (( print_pane )); then
    local _TUM_OPT_PRINT_PANE=1 _TUM_OPT_QUIET="$quiet"
    local -a ids=() r; for r in "${rows[@]}"; do ids+=("${r%%$'\t'*}"); done
    _tum_core_emit "${ids[@]:-}"; return 0
  fi
  (( quiet )) && return 0

  # project rows to the chosen columns (FCOLS) before emitting.
  # PARITY-FIX: split on a unit separator (\x1f), NOT on raw tabs. `IFS=$'\t'
  # read -ra` treats tab as IFS-whitespace and COLLAPSES consecutive tabs, so an
  # empty field (layout, home, geom are frequently empty) is dropped and every
  # later column shifts left — `type` then appears under `home`, which is the
  # "ls shows nothing in Home while query does" discrepancy. The same trick
  # _tum_scan_record uses: swap tabs for a non-whitespace sentinel first, so
  # empties are preserved and columns stay aligned. The emitted row keeps `-`
  # for empties, so downstream renderers (_tum_ls_table, the json loop) see no
  # consecutive tabs.
  _tum_query_project() {
    local row col idx val out="" ci _r
    local -A pos=(); local i=0 c; for c in "${COLS[@]}"; do pos[$c]=$((i++)); done
    local -a _qv=()
    while IFS= read -r row; do
      _r="${row//$'\t'/$'\x1f'}"
      IFS=$'\x1f' read -ra _qv <<<"$_r"
      out=""
      for col in "${FCOLS[@]}"; do
        ci="${pos[$col]}"
        printf -v val '%s' "${_qv[$ci]:--}"
        out+="${out:+$'\t'}$val"
      done
      printf '%s\n' "$out"
    done
  }
  local -a projs=() r
  if (( ${#rows[@]} )); then
    while IFS= read -r r; do projs+=("$r"); done < <(printf '%s\n' "${rows[@]}" | _tum_query_project)
  fi

  if [[ "$fmt" == json ]]; then
    printf '['
    local first=1 row col idx val ci _r
    local -A posj=(); local j=0 cc; for cc in "${COLS[@]}"; do posj[$cc]=$((j++)); done
    local -a _jv=()
    for row in "${projs[@]}"; do
      (( first )) || printf ','; first=0
      # PARITY-FIX: same unit-separator split as _tum_query_project (projs rows
      # already carry `-` for empties so this is belt-and-suspenders, but a future
      # caller feeding raw rows here must not collapse empty fields again).
      _r="${row//$'\t'/$'\x1f'}"
      IFS=$'\x1f' read -ra _jv <<<"$_r"
      printf '{'
      local kf=1
      for col in "${FCOLS[@]}"; do
        ci="${posj[$col]}"
        (( kf )) || printf ','; kf=0
        printf '"%s":"%s"' "$col" "${_jv[$ci]:--}"
      done
      printf '}'
    done
    printf ']\n'
    return 0
  fi

  # header (projected columns)
  local hdr="" hc=1 h
  for h in "${FCOLS[@]}"; do hdr+="${hdr:+$'\t'}$h"; done

  if [[ "$fmt" == table ]]; then
    # PARITY-FIX: do NOT pipe $hdr into stdin. _tum_ls_table already prints its
    # own header from "${FCOLS[@]}"; piping the header in made it appear twice
    # (once as the table header, once as the first data row).
    local termw="${COLUMNS:-}"; [[ -n "$termw" ]] || termw="$(tput cols 2>/dev/null)" || termw=80
    if (( ${#projs[@]} )); then
      printf '%s\n' "${projs[@]}" | _tum_ls_table 1 "$termw" "${FCOLS[@]}"
    else
      _tum_ls_table 1 "$termw" "${FCOLS[@]}" </dev/null
    fi
  else  # tsv
    printf '%s\n' "$hdr"
    printf '%s\n' "${projs[@]:-}"
  fi
}
