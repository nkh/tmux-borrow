# lib/cmd/adopt.sh — the cmd_adopt command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

tum_state_init() {                        # tum_state_init <pane> <util> <host> <home> <slot> <geom> <src> <lay> <push> [exit]
  local pane="$1"
  _tum_stamp "$pane" @tum-util    "$2"
  _tum_stamp "$pane" @tum-host    "$3"
  _tum_stamp "$pane" @tum-home    "$4"
  _tum_stamp "$pane" @tum-slot    "$5"
  _tum_stamp "$pane" @tum-geometry "$6"
  _tum_stamp "$pane" @tum-src     "$7"
  _tum_stamp "$pane" @tum-layout  "$8"
  _tum_stamp "$pane" @tum-session "${TUM_INIT_SESSION:-}"
  _tum_stamp "$pane" @tum-push    "${9:-}"
  _tum_stamp "$pane" @tum-exit    "${10:-}"
  _tum_stamp "$pane" @tum-start   "$(date +%s)"   # creation time, for `tum ls` Age (issue 12)
}

cmd_adopt() {                              # cmd_adopt [name] [--others|--window] [--hide] [--pane <idx>|--pane-id %id] [-o <path>] [--session <name>] — adopt a pane / window
  local name="" others=0 hide=0 outfile="" pane pid
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help adopt; return $? ;;
      --window|--others) others=1; shift ;;        # C4: --others is the new name; --window kept as an alias
      --hide) hide=1; shift ;;                      # C4: park the adopted pane(s) hidden (tum_park)
      -o|--output) [[ $# -ge 2 ]] || { _tum_err "tum adopt: -o needs a path"; return 2; }; outfile="$2"; shift 2 ;;
      -*) _tum_err "tum adopt: unknown option: $1"; return 2 ;;
      *) [[ -z "$name" ]] && name="$1" || { _tum_err "tum adopt: unexpected extra argument: $1"; return 2; }; shift ;;
    esac
  done
  # --pane <index> / --pane-id <id> (resolved to an id by the dispatcher) and
  # --others are mutually exclusive: --others adopts every OTHER pane; --pane
  # adopts one specific pane.
  if (( others )) && [[ -n "${_TUM_OPT_PANE:-}" ]]; then
    _tum_err "tum adopt: --pane and --others are mutually exclusive"; return 2
  fi
  if (( others )); then
    _tum_adopt_window "$hide" "${_TUM_OPT_SESSION:-}"; return $?
  fi
  # -o/--output writes the .util definition to <path> instead of the default
  # $XDG_CONFIG_HOME/tum/<name>.util. With no name, derive it from the path's
  # basename (strip .util): `tum adopt -o ./editor.util` names the utility "editor".
  if [[ -n "$outfile" && -z "$name" ]]; then
    name="$(basename "$outfile")"; name="${name%.util}"
    [[ -n "$name" ]] || { _tum_err "tum adopt: -o path has no usable name"; return 2; }
  fi
  # FEAT-4: --pane <index> / --pane-id <id> (resolved to an id by the dispatcher)
  # adopts that specific pane instead of the focused one. adopt targets an
  # UNMANAGED pane (the opposite of every other --pane-aware command, which act
  # on managed panes via _tum_pane_override), so it does its own exists/not-managed
  # check here.
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then
    pane="$_TUM_OPT_PANE"
    _tm display-message -p -t "$pane" '#{pane_id}' >/dev/null 2>&1 \
      || { _tum_err "tum adopt: pane $pane does not exist"; return 2; }
    tum_state_has_prefix "$pane" && { _tum_err "tum adopt: pane $pane is already managed"; return 1; }
  else
    pane="$(tum_current_pane)"
  fi
  if [[ -z "$name" ]]; then                # anon: mark the current pane a temporary utility
    [[ -z "$outfile" ]] || { _tum_err "tum adopt: -o/--output requires a named adopt (anon writes no .util)"; return 2; }
    tum_state_init "$pane" "adopt-$pane" "$pane" "" "" "" "adopted-anon" "" ""
  else                                     # named: capture cmd/args/cwd/env and write <name>.util (or -o path)
    pid="$(_tm display-message -p -t "$pane" '#{pane_pid}')"
    local -a argv=()
    local x
    while IFS= read -rd '' x; do argv+=("$x"); done < "/proc/$pid/cmdline"
    local cmd="${argv[0]:-}" args="" i tok q
    local -a parts=()
    for ((i=1; i<${#argv[@]}; i++)); do
      tok="${argv[i]}"
      if [[ "$tok" == *' '* || "$tok" == *\'* ]]; then q="${tok//\'/\'\\\'\'}"; parts+=("'$q'")
      else parts+=("$tok"); fi
    done
    args="${parts[*]}"
    local cwd; cwd="$(readlink -f "/proc/$pid/cwd" 2>/dev/null)"
    local d f e k v
    if [[ -n "$outfile" ]]; then
      f="$outfile"; d="$(dirname "$f")"; mkdir -p "$d"
    else
      d="$(tum_defs_dir)"; mkdir -p "$d"; f="$d/$name.util"
    fi
    {
      printf 'command: %s\n' "$cmd"
      [[ -n "$args" ]] && printf 'args: %s\n' "$args"
      [[ -n "$cwd" ]] && printf 'cwd: %s\n' "$cwd"
      while IFS= read -rd '' e; do
        k="${e%%=*}"; v="${e#*=}"
        [[ "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue   # valid var names only
        [[ "$k" == command || "$k" == args || "$k" == cwd || "$k" == slot || "$k" == input || "$k" == use-process-env ]] && continue
        printf '%s: %s\n' "$k" "$v"
      done < "/proc/$pid/environ"
    } > "$f"
    tum_state_init "$pane" "$name" "$pane" "" "" "" "adopted-named" "" ""
  fi
  # geometry rework (bug 1): adopt stamps the pane's CURRENT placement — side,
  # anchor, geometry, window dims — so a later hide/flip restores the pane to
  # the exact spot it lived in before adoption. Without this an adopted pane
  # rejoined right at 50/50 + a hard resize, destroying the arrangement.
  tum_state_set "$pane" position "$(_tum_geom_side_of "$pane")"
  tum_geom_capture "$pane"
  # FEAT-3 (#3): --session <name> parks the adopted pane into the named lot
  # <name> — the pane leaves the current window and lives in <name> (hidden
  # there, like --hide but a user-named lot). Flip it back with `tum flip
  # <slot>`. --hide + --session parks in <name> (same result); --hide alone
  # parks in the default hidden lot. --session is read from the global stripped
  # by the dispatcher (position-independent: before or after the command).
  if [[ -n "${_TUM_OPT_SESSION:-}" ]]; then
    tum_ensure_session "$_TUM_OPT_SESSION" || { _tum_err "tum adopt: cannot create session $_TUM_OPT_SESSION"; return 1; }
    tum_state_set "$pane" session "$_TUM_OPT_SESSION"
    tum_park "$pane" || return 1
  elif (( hide )); then
    tum_park "$pane" || return 1   # C4: --hide parks the adopted pane hidden (default lot)
  fi
  _tum_result "$pane"; return 0
}
