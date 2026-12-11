# lib/cmd/check.sh — the cmd_check command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_check() {                               # cmd_check [--cleanup|--dead] — report orphans, or reap them (MERGE-1)
  # No flag: read-only orphan report (host pane gone, utility still alive);
  #   exit 0 clean / 1 orphans.
  # --cleanup: re-home orphans (what 'tum cleanup --orphans' did) — move them to
  #   the hidden session and clear host.
  # --dead: kill panes whose command has exited (what 'tum cleanup --dead' did),
  #   honoring the exit policy (keep / keep:failed / close / shell).
  # --hidden is gone; 'tum cleanup' is gone.
  local mode="" id line utilv hostv pushv allhost found=0 reaped=0 dead
  local -A _TUM_REC=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help check; return $? ;;
      --cleanup) mode=cleanup; shift ;;
      --dead)    mode=dead; shift ;;
      --hidden)  _tum_err "tum check: --hidden is gone (use 'tum close' to remove hidden utilities)"; return 2 ;;
      --orphans|--all) _tum_err "tum check: $1 is not accepted (use --cleanup or --dead)"; return 2 ;;
      --repair) _tum_err "tum check: --repair is gone — state is no longer mirrored to the pane title, so there is nothing to sync"; return 2 ;;
      *) _tum_err "tum check: unknown option: $1"; return 2 ;;
    esac
  done
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"
    if [[ -z "$mode" ]]; then                  # read-only orphan report
      [[ -n "$hostv" ]] || continue
      if ! grep -qx "$hostv" <<<"$allhost"; then
        utilv="${_TUM_REC[util]}"
        printf '! %-14s host=%s gone (pane %s)\n' "$utilv" "$hostv" "$id"
        found=1
      fi
    elif [[ "$mode" == "cleanup" ]]; then      # re-home orphans
      if [[ -n "$hostv" ]] && ! grep -qx "$hostv" <<<"$allhost"; then
        tum_ensure_hidden
        _tm move-pane -s "$id" -t "$(tum_hidden_session):" -d 2>/dev/null && tum_state_set "$id" host ""
        reaped=$((reaped+1))
      fi
    elif [[ "$mode" == "dead" ]]; then         # kill exited panes (exit policy gates the reap)
      dead="$(_tm display-message -p -t "$id" '#{pane_dead}' 2>/dev/null)"
      [[ "$dead" == "1" ]] || continue
      local ex="${_TUM_REC[exit]:-close}" reap=1 st
      if [[ "$ex" == "keep" ]]; then reap=0
      elif [[ "$ex" == "keep:failed" ]]; then st="$(_tm display-message -p -t "$id" '#{pane_dead_status}' 2>/dev/null)"; [[ "$st" == "0" ]] || reap=0; fi
      if [[ "$reap" == "1" ]]; then
        tum_state_wipe "$id" 2>/dev/null || true
        _tm kill-pane -t "$id" 2>/dev/null || true
        reaped=$((reaped+1))
      fi
    fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  _tum_say 'reaped %d pane(s)\n' "$reaped"
  return "$found"
}