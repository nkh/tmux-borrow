# lib/cmd/toggle.sh — the cmd_toggle command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

# _tum_toggle_session <host> -> "tum-toggle-<host-id-without-%>" (the per-host
# stash for toggle utilities). Each host gets its own single-slot lot.
_tum_toggle_session() { printf 'tum-toggle-%s\n' "${1#%}"; }

cmd_toggle() {                             # cmd_toggle [name] [-n|--new] [-P|--picker] [--hidden] [--name <n>] [-- <cmd...>] — per-host single-slot side-pane
  _tum_reset_overrides
  local host name="" adhoc_name="" owned=0 hidden=0 tid pane hostv id sess
  local -a adhoc=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help toggle; return $? ;;
      -n|--new)  owned=1; shift ;;                 # named utility is created owned (home=host)
      -P|--picker) shift ;;                        # accepted for consistency; toggle is single-slot per host
      --bg|--background|--hidden) hidden=1; shift ;;            # C5: create the side-pane hidden (parked)
      --name) [[ $# -ge 2 ]] || { _tum_err "tum toggle: --name needs a value"; return 2; }; adhoc_name="$2"; shift 2 ;;  # C5: name an ad-hoc side-pane
      --|--run) shift; while [[ $# -gt 0 ]]; do adhoc+=("$1"); shift; done ;;   # C5: ad-hoc command (parity with borrow/run)
      -*) _tum_err "tum toggle: unknown option: $1"; return 2 ;;
      *) [[ -z "$name" ]] && name="$1"; shift ;;
    esac
  done
  # C5/A3: reject conflicting option combos BEFORE the existing-pane lookup, so
  # `tum toggle <util> --hidden` / `-- <cmd>` / `--name` errors even when a
  # toggle pane already exists (otherwise the lookup short-circuits the check
  # and the conflict is silently swallowed — test 97 E).
  if [[ -n "$name" ]] && { [[ -n "$adhoc_name" || $hidden -eq 1 || ${#adhoc[@]} -gt 0 ]]; }; then
    _tum_err "tum toggle: --name/--hidden/-- <cmd> are for ad-hoc side-panes; use them without a utility name"; return 2
  fi
  host="$(tum_current_pane)"
  tid="$(_tum_toggle_session "$host")"
  # find this host's toggle utility: a managed pane with @tum-session == tid
  pane=""
  while IFS=$'\t' read -r id sess; do
    [[ "$sess" == "$tid" ]] || continue
    pane="$id"; break
  done < <(_tm list-panes -a -F $'#{pane_id}\t#{@tum-session}' 2>/dev/null)
  if [[ -n "$pane" ]]; then
    hostv="$(tum_state_get "$pane" host 2>/dev/null)"
    if [[ -n "$hostv" ]]; then
      tum_park "$pane" || return 1; _tum_result "$pane"; return 0   # shown -> hide
    fi
    tum_unpark "$pane" "$host" || return 1; _tum_result "$pane"; return 0  # hidden -> show
  fi
  # none -> create. A named definition borrows [--owned] <name>; otherwise an
  # ad-hoc side-pane routed through cmd_borrow for parity with borrow/run (C5:
  # -- <cmd>, --hidden, --name). The default is bash when no command is given,
  # which is exactly what cmd_borrow --owned -- bash does (same _tum_adhoc_create
  # call the old hardcoded path made), so bare `tum toggle` is unchanged.
  tum_ensure_session "$tid"
  if [[ -n "$name" ]]; then
    if [[ -n "$adhoc_name" || $hidden -eq 1 || ${#adhoc[@]} -gt 0 ]]; then
      _tum_err "tum toggle: --name/--hidden/-- <cmd> are for ad-hoc side-panes; use them without a utility name"; return 2
    fi
    if (( owned )); then pane="$(cmd_borrow --owned "$name" 2>/dev/null)" || return 1
    else pane="$(cmd_borrow "$name" 2>/dev/null)" || return 1; fi
  else
    local -a bo=(--owned)
    (( hidden )) && bo+=(--hidden)
    [[ -n "$adhoc_name" ]] && bo+=(--name "$adhoc_name")
    if [[ ${#adhoc[@]} -gt 0 ]]; then bo+=(-- "${adhoc[@]}"); else bo+=(-- bash); fi
    pane="$(cmd_borrow "${bo[@]}" 2>/dev/null)" || { _tum_err "tum toggle: could not create the side-pane"; return 1; }
  fi
  tum_state_set "$pane" session "$tid"
  _tum_result "$pane"
}
