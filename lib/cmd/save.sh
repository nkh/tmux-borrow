# lib/cmd/save.sh — the cmd_save command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

# _tum_verbose_p — return 0 (true) when success narration is on, else 1.
# SILENT-1: action commands (close/check --cleanup/config-set/save/adopt) stay
# quiet on a terminal unless -v/--verbose or @tum-verbose. @tum-verbose is re-read
# live so the test harness (which sets it after source time) and a per-call -v
# both work, exactly like _tum_err.
_tum_verbose_p() {
  (( ${_TUM_OPT_VERBOSE:-0} )) && return 0
  case "$(_tm show-options -g -v @tum-verbose 2>/dev/null || true)" in on|1) return 0 ;; esac
  return 1
}

cmd_save() {                               # cmd_save [--json] [-o <path>] [--window [<id>]] — snapshot managed panes (flat) or the current window's tree
  # Default: layout-format fragments to stdout (one block per stash
  # session, copy-pasteable into a .layout file). --json: a JSON array of flat
  # records. --window: snapshot the CURRENT window's pane tree (the V2
  # nested-tree reconstruction via lib/tree.sh) as a restorable JSON —
  # this is what `tum save --window` did; `tum save --window` is now an alias for
  # `tum save --window`. `tum restore` replays a --window snapshot.
  local json=0 outfile="" winmode=0 win=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help save 2>/dev/null || { echo "tum save [--json] [-o <path>] [--window [<id>]]" >&2; return 0; } ;;
      -j|--json) json=1; shift ;;
      -o) [[ $# -ge 2 ]] || { _tum_err "tum save: -o needs a path"; return 2; }; outfile="$2"; shift 2 ;;
      --window) winmode=1; shift; [[ -n "${1:-}" && "$1" != -* ]] && { win="$1"; shift; } ;;
      *) _tum_err "tum save: unknown option: $1"; return 2 ;;
    esac
  done
  if (( winmode )); then
    # --window: snapshot the current window's pane tree (restorable by `tum restore`).
    # Native bash engine (lib/tree.sh) — #51 removed the python tum-tree.py.
    local host w jsonout
    host="$(tum_current_pane)"
    w="$(_tm display-message -p -t "$host" '#{window_id}')"
    [[ -n "$win" ]] && w="$win"
    TUM_SOCKET="${TUM_SOCKET:-}" jsonout="$(_tum_tree_reconstruct "$w")" \
      || { _tum_err "tum save: --window reconstruction failed"; return 1; }
    if [[ -n "$outfile" ]]; then printf '%s\n' "$jsonout" > "$outfile"; _tum_verbose_p && echo "saved window $w -> $outfile" >&2;
    else printf '%s\n' "$jsonout"; fi
    return 0
  fi
  # gather records: pane<TAB>session<TAB>util<TAB>ns<TAB>cmd<TAB>visible<TAB>host<TAB>slot<TAB>geom<TAB>src
  local id line util layout sess ns cmd vis host slot geom src recs
  local -A _TUM_REC=()
  recs=""
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    util="${_TUM_REC[util]}"; layout="${_TUM_REC[layout]}"
    [[ -n "$util" ]] || continue
    sess="${_TUM_REC[session]}"                # F3: state fields read from the scan row, not per-pane tum_state_get
    [[ -n "$sess" ]] || sess="$(tum_hidden_session)"
    ns="${layout%%:*}"
    host="${_TUM_REC[host]}"
    slot="${_TUM_REC[slot]}"
    geom="${_TUM_REC[geometry]}"
    src="${_TUM_REC[src]}"
    cmd="$(_tm display-message -p -t "$id" '#{pane_current_command}' 2>/dev/null)"
    [[ -n "$host" ]] && vis="yes" || vis="no"
    recs+="${id}"$'\t'"${sess}"$'\t'"${util}"$'\t'"${ns}"$'\t'"${cmd}"$'\t'"${vis}"$'\t'"${host}"$'\t'"${slot}"$'\t'"${geom}"$'\t'"${src}"$'\n'
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS" 2>/dev/null)

  local out
  if (( json )); then
    out='['
    local first=1 line
    while IFS=$'\t' read -r id sess util ns cmd vis host slot geom src; do
      [[ -n "$id" ]] || continue
      (( first )) || out+=','
      first=0
      out+=$(printf '{"session":"%s","pane":"%s","util":"%s","namespace":"%s","command":"%s","visible":%s,"host":"%s","slot":"%s","geometry":"%s","src":"%s"}' \
        "$sess" "$id" "$util" "$ns" "$cmd" "$([[ "$vis" == yes ]] && echo true || echo false)" "$host" "$slot" "$geom" "$src")
    done <<<"$recs"
    out+=']'$'\n'
  else
    out=""
    local cur="" line id sess util ns cmd vis host slot geom src anchor
    while IFS=$'\t' read -r id sess util ns cmd vis host slot geom src; do
      [[ -n "$id" ]] || continue
      if [[ "$sess" != "$cur" ]]; then
        cur="$sess"
        out+=$'\n'"# session: $sess"$'\n'
      fi
      anchor="$host"; [[ -z "$anchor" ]] && anchor="(hidden)"
      out+="# pane=$id host=$host slot=$slot src=$src visible=$vis command=$cmd"$'\n'
      out+="$util: anchor=$anchor, side=right, size=${geom:--}"$'\n'
    done <<<"$recs"
  fi
  if [[ -n "$outfile" ]]; then printf '%s' "$out" > "$outfile"; else printf '%s' "$out"; fi
}
