# lib/cmd/create.sh — the cmd_create command: the creation primitive.
#
# Make a new pane running a command, beside a host or parked directly in a
# stash. A thin wrapper over the tested helpers _tum_borrow_create (named util),
# _tum_adhoc_create (--run command), and _tum_create_pooled (park-at-create).
# Always creates fresh (no reuse) — for reuse/show of an existing instance, use
# `tum borrow` or `tum move`. The user-facing commands compose from this:
#   borrow's create half, complete's create half, toggle's create step, and
#   restore (N creates from a saved layout).
# Output is tty-aware via _tum_core_emit: the new pane's id is printed when
# stdout is a pipe (a script, $()) and silent in an interactive terminal.

cmd_create() {                            # cmd_create [util|--run <cmd...>] [--to <host>] [--park <stash>] [options]
  _tum_reset_overrides
  local name="" adhoc=0 owned=0 park_lot="" bg=0 to="" to_set=0 size="" focus=""
  local home="" print_pane=0 quiet=0 json=0
  local -a run=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help create; return $? ;;
      --owned)          owned=1; shift ;;                       # bind home to the host (only it can flip it back)
      --pool)           owned=0; shift ;;                       # leave reusable by any host (the default)
      --new)            shift ;;                                # create always creates fresh; accepted for parity with borrow
      --park)           [[ $# -ge 2 ]] || { _tum_err "tum create: --park needs a stash name"; return 2; }; park_lot="$2"; shift 2 ;;
      --bg|--background|--hidden) bg=1; shift ;;                # create directly in the default stash (hidden)
      --to)             [[ $# -ge 2 ]] || { _tum_err "tum create: --to needs a host pane id"; return 2; }; to="$2"; to_set=1; shift 2 ;;
      --to-current)     to=""; to_set=1; shift ;;
      --side|--position) [[ $# -ge 2 ]] || { _tum_err "tum create: $1 needs right|left|top|bottom"; return 2; }; _TUM_OPT_POSITION="$2"; shift 2 ;;
      --size)           [[ $# -ge 2 ]] || { _tum_err "tum create: --size needs WxH|W%xH%|N"; return 2; }; size="$2"; shift 2 ;;
      --focus)          focus=1; shift ;;
      --no-focus)       focus=0; shift ;;
      --name)           [[ $# -ge 2 ]] || { _tum_err "tum create: --name needs a value"; return 2; }; name="$2"; shift 2 ;;
      --util)           [[ $# -ge 2 ]] || { _tum_err "tum create: --util needs a name"; return 2; }; name="$2"; shift 2 ;;
      -t|--tag|--slot)  [[ $# -ge 2 ]] || { _tum_err "tum create: $1 needs a key"; return 2; }; _TUM_TAG="$2"; shift 2 ;;
      -s|--set)         [[ $# -ge 2 ]] || { _tum_err "tum create: $1 needs key=value"; return 2; }; _TUM_SETS+="${_TUM_SETS:+$'\n'}$2"; shift 2 ;;
      -f|--profile)     [[ $# -ge 2 ]] || { _tum_err "tum create: $1 needs a file"; return 2; }; _TUM_DEFFILE="$2"; shift 2 ;;
      --check-size)     _TUM_OPT_CHECK_SIZE=1; shift ;;
      --check-minimum-size) _TUM_OPT_CHECK_MIN=1; shift ;;
      --print-pane-id)  print_pane=1; shift ;;
      --json)           json=1; shift ;;
      --quiet)          quiet=1; shift ;;
      -P|--picker)      _TUM_OPT_PICKER=1; shift ;;
      --|--run)         adhoc=1; shift; while [[ $# -gt 0 ]]; do run+=("$1"); shift; done ;;
      -*)               _tum_err "tum create: unknown option: $1"; return 2 ;;
      *)                [[ -z "$name" ]] && name="$1" || { _tum_err "tum create: unexpected argument: $1"; return 2; }; shift ;;
    esac
  done
  # F11: validate --tag / --set values before they are stamped onto @tum-*
  if [[ -n "${_TUM_TAG:-}" ]]; then
    _tum_valid_name "$_TUM_TAG" "slot (--tag)" || return $?
    _tum_slot_is_taken "$_TUM_TAG" && { echo "tum create: --tag '$_TUM_TAG' is already in use by another utility" >&2; return 1; }
  fi
  if [[ -n "${_TUM_SETS:-}" ]]; then
    local _sline
    while IFS= read -r _sline; do
      [[ "$_sline" == *=* ]] || { _tum_err "tum create: --set needs key=value: $_sline"; return 2; }
      _tum_valid_name "${_sline#*=}" "set value" || return $?
    done <<<"$_TUM_SETS"
  fi
  # resolve the host (--to <pane-id>, else the focused pane)
  local host; if (( to_set )); then host="$to"; else host="$(tum_current_pane)"; fi
  [[ -n "$host" ]] || { _tum_err "tum create: no host pane (use --to <pane-id>)"; return 1; }
  (( owned )) && home="$host"
  # park-at-create routing: --park <lot> / --bg / global --session all land the
  # pane directly in a stash (hidden, @tum-host empty) — no host split, no flash.
  if [[ -n "$park_lot" ]]; then
    tum_ensure_session "$park_lot" || { _tum_err "tum create: cannot create stash '$park_lot'"; return 1; }
    _TUM_POOL_SESSION="$park_lot"; _TUM_OPT_BG=1
  elif (( bg )); then
    _TUM_OPT_BG=1
  elif [[ -n "${_TUM_OPT_SESSION:-}" ]]; then
    tum_ensure_session "$_TUM_OPT_SESSION" || { _tum_err "tum create: cannot create stash '$_TUM_OPT_SESSION'"; return 1; }
    _TUM_POOL_SESSION="$_TUM_OPT_SESSION"; _TUM_OPT_BG=1
  fi
  # create the pane
  local pane
  if (( adhoc )); then
    [[ ${#run[@]} -gt 0 ]] || { _tum_err "tum create: -- needs a command"; return 2; }
    local aname="${name:-${run[0]##*/}}"; aname="${aname:-adhoc}"
    _tum_valid_name "$aname" "adhoc name" || return $?
    pane="$(_tum_adhoc_create "$host" "$home" "$aname" "${run[@]}")" || return 1
  else
    [[ -n "$name" ]] || { name="$(_tum_pick_def)"; [[ -n "$name" ]] || return 1; }
    _tum_valid_name "$name" "utility name" || return $?
    local def="${_TUM_DEFFILE:-$(tum_defs_path "$name" 2>/dev/null)}"
    if [[ -n "$def" && "$def" == *.layout ]]; then
      [[ -n "${_TUM_OPT_POSITION:-}" || -n "$size" ]] && { _tum_err "tum create: --side/--size apply to utilities, not layouts"; return 2; }
      pane="$(_tum_borrow_layout "$name" "$host" "$home")" || return 1
    else
      pane="$(_tum_borrow_create "$name" "$host" "$home")" || return 1
    fi
  fi
  [[ -n "$size" ]] && _tum_apply_size "$pane" "$size"
  [[ "$focus" == "1" ]] && { _tm select-pane -t "$pane" 2>/dev/null || true; }
  local _TUM_OPT_PRINT_PANE=$(( ${_TUM_OPT_PRINT_PANE:-0} | print_pane ))
  local _TUM_OPT_QUIET=$(( ${_TUM_OPT_QUIET:-0} | quiet ))
  local _TUM_OPT_JSON=$(( ${_TUM_OPT_JSON:-0} | json ))
  _tum_core_emit "$pane"
}
