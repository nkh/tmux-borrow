# lib/cmd/borrow.sh — the cmd_borrow command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tum_pick_def_path() {                    # _tum_pick_def_path [extra-dir] -> full path of a picked .util/.layout
  # `tum borrow --picker [dir]` uses this: list every .util/.layout in the config
  # dir AND (if given) in <extra-dir>, pop a chooser, return the full path of the
  # pick. Items are "full-path\tname" so tpick shows the name (field 2) while the
  # returned key (field 1) is the unambiguous full path — needed when the same
  # name exists in both dirs. The preview cats the full path (field 1).
  local extra="${1:-}" items out defdir f
  items="$(mktemp)"; out="$(mktemp)"
  defdir="$(tum_defs_dir)"
  { [[ -d "$defdir" ]] && for f in "$defdir"/*.util "$defdir"/*.layout; do [[ -f "$f" ]] || continue; printf '%s\t%s\n' "$f" "$(_tum_def_label "$f")"; done; } >> "$items"
  if [[ -n "$extra" && -d "$extra" ]]; then
    for f in "$extra"/*.util "$extra"/*.layout; do [[ -f "$f" ]] || continue; printf '%s\t%s\n' "$f" "$(_tum_def_label "$f")"; done >> "$items"
  fi
  tum_picker "borrow: pick a utility or layout" "$items" "$out" "cat {1} 2>/dev/null || true"
  [[ -s "$out" ]] && cat "$out"
  rm -f "$items" "$out"
}

# tum_resolve <name> -> echo "action<TAB>pane" on stdout: none (already bound to
# this host), show (a hidden instance to bring back), or create (no reusable
# instance). Resolution order: host-bound -> hidden (one, or chooser if several)
# -> create. F5: returns via stdout (no side-effect globals); the chooser menu
# goes to stderr so `$(tum_resolve)` captures only the result.
tum_resolve() {                           # tum_resolve <name> -> echo "action<TAB>pane" (none|show|create). F5: stdout, no globals.
  local name="$1" host id line hostv homev pushv allhost
  local -A _TUM_REC=()
  host="$(tum_current_pane)"
  local -a hidden=()
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ "${_TUM_REC[util]}" == "$name" ]] || continue
    hostv="${_TUM_REC[host]}"
    if [[ "$hostv" == "$host" ]]; then
      printf 'none\t%s\n' "$id"; return 0
    fi
    if [[ -z "$hostv" ]] || ! grep -qx "$hostv" <<<"$allhost"; then
      pushv="${_TUM_REC[push]}"
      [[ -z "$pushv" ]] || continue
      homev="${_TUM_REC[home]}"
      if [[ -z "$homev" ]] || [[ "$homev" == "$host" ]]; then
        hidden+=("$id")
      fi
    fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#hidden[@]}" in
    0) printf 'create\t\n' ;;
    1) printf 'show\t%s\n' "${hidden[0]}" ;;
    *) printf 'show\t%s\n' "$(_tum_pick "borrow $name: pick an instance" "${hidden[@]}")" ;;
  esac
}

_tum_borrow_show() {                      # _tum_borrow_show <pane> <host> — join hidden pane beside host on its sticky side
  local pane="$1" host="$2" side flags
  # Honor the sticky @tum-position (set at create / by `tum position`) so a
  # brought-back pane rejoins on the SAME side it was created on, not tmux's
  # -h default. Falls back to -h then -v if the side flags fail (narrow host).
  side="$(tum_state_get "$pane" position 2>/dev/null)"
  [[ -n "$side" ]] && flags="$(_tum_side_flags "$side" 2>/dev/null || true)"
  if [[ -n "${flags:-}" ]]; then
    # shellcheck disable=SC2086
    _tm join-pane $flags -s "$pane" -t "$host" -d 2>/dev/null \
      || _tm join-pane -h -s "$pane" -t "$host" -d 2>/dev/null \
      || _tm join-pane -v -s "$pane" -t "$host" -d 2>/dev/null \
      || { _tum_err "tum: could not show pane $pane beside $host (join-pane failed)"; return 1; }
  else
    _tm join-pane -h -s "$pane" -t "$host" -d 2>/dev/null \
      || _tm join-pane -v -s "$pane" -t "$host" -d 2>/dev/null \
      || { _tum_err "tum: could not show pane $pane beside $host (join-pane failed)"; return 1; }
  fi
  tum_state_set "$pane" host "$host"
}

# _tum_borrow_preview <name> <host> [home] — resolve the def, split an EMPTY
# placeholder running the controller, block until it signals place/cancel, then
# either re-split the host with the real utility at the chosen geometry (place)
# or kill the placeholder and restore the window (cancel). No state is stamped
# until place, so cancel leaves no @tum-* cruft. Dual bash/perl (perl: borrow_preview).
_tum_borrow_preview() {
  local name="$1" host="$2" home="${3:-}" def parsed cmd args cwd pane slot declared side exitv min
  if [[ -n "${_TUM_DEFFILE:-}" ]]; then
    def="$_TUM_DEFFILE"; [[ -f "$def" ]] || { _tum_err "tum borrow: no such definition file: $def"; return 1; }
  else
    def="$(tum_defs_path "$name")" || { _tum_err "tum borrow: no definition for '$name'"; return 1; }
  fi
  parsed="$(tum_defs_parse "$def")"
  [[ -z "${_TUM_SETS:-}" ]] || parsed="$(tum_defs_apply_set "$parsed" "$_TUM_SETS")"
  cmd="$(tum_defs_get command <<<"$parsed")"; [[ -n "$cmd" ]] || { _tum_err "tum borrow: '$name' has no command"; return 1; }
  args="$(tum_defs_get args <<<"$parsed")"; cwd="$(tum_defs_get cwd <<<"$parsed")"; min="$(tum_defs_get min-size <<<"$parsed")"
  tum_prompt_inputs "$parsed" || return 1
  cmd="$(tum_subst_inputs "$cmd")"; cwd="$(tum_subst_inputs "$cwd")"
  tum_validate "$cmd" "$parsed" || { _tum_err "tum borrow: command '$cmd' not found"; return 1; }
  tum_argv "$args"
  local -a argv=("$cmd") tok; for tok in "${_TUM_ARGV[@]}"; do argv+=("$(tum_subst_inputs "$tok")"); done
  local cmdstr; cmdstr="$(_tum_argv_cmdstr "${argv[@]}")"
  exitv="$(tum_defs_get exit <<<"$parsed")"; exitv="${exitv:-close}"; cmdstr="$(_tum_exit_cmdstr "$exitv" "$cmdstr")"
  local -a enva=() envp; while IFS= read -r envp; do enva+=("$envp"); done <<<"$(tum_apply_env "$parsed")"
  declared="$(tum_defs_get slot <<<"$parsed")"; declared="${_TUM_TAG:-$declared}"; slot="$(tum_slot_for "$host" "$declared")"
  side="${_TUM_OPT_POSITION:-$(_tum_default_side)}"
  local -a sflags=()
  case "$side" in right) sflags=(-h);; left) sflags=(-h -b);; bottom) sflags=(-v);; top) sflags=(-v -b);; *) _tum_err "tum: bad side '$side'"; return 1;; esac
  # capture the window geometry so cancel can restore it
  local win snap out ctrl sidef
  win="$(_tm display-message -p -t "$host" '#{window_id}' 2>/dev/null)"
  snap="$(_tm list-panes -t "$win" -F '#{pane_id} #{pane_left} #{pane_top} #{pane_width} #{pane_height}' 2>/dev/null)"
  out="$(mktemp)"; rm -f "$out"; ctrl="$(mktemp)"; sidef="$(mktemp)"; rm -f "$sidef"
  printf '%s\n' "$host" > "$sidef"
  TUM_PREVIEW_SIDE="$side" _tum_preview_ctrl_write "$ctrl" "$out" "${min:-}" "$sidef"
  pane="$(_tm split-window "${sflags[@]}" -F '#{pane_id}' -P -d -t "$host" "bash $ctrl $out ${min:-0} $sidef")" \
    || { _tum_err "tum borrow: interactive split failed"; rm -f "$ctrl" "$sidef"; return 1; }
  # block until the controller signals (place/cancel); ~60s timeout
  local i
  for ((i=0; i<600; i++)); do [[ -e "$out" ]] && break; sleep 0.1; done
  local outcome; outcome="$(cat "$out" 2>/dev/null)"
  # the side the user cycled to (unchanged when no side key was pressed)
  # sidef layout: line 1 = join target (host), line 2 = chosen side
  local placed_side="$side"; [[ -s "$sidef" ]] && placed_side="$(sed -n '2p' "$sidef" 2>/dev/null)"
  [[ -z "$placed_side" ]] && placed_side="$side"
  rm -f "$ctrl" "$out" "$sidef"
  case "$side" in right) sflags=(-h);; left) sflags=(-h -b);; bottom) sflags=(-v);; top) sflags=(-v -b);; *) _tum_err "tum: bad side '$side'"; return 1;; esac
  case "$placed_side" in
    right) sflags=(-h);; left) sflags=(-h -b);; bottom) sflags=(-v);; top) sflags=(-v -b);;
  esac
  case "$outcome" in
    place)
      # capture the placeholder's size in the split dimension, then re-split the
      # host with the real utility at that size (re-split carries env via -e;
      # respawn-pane drops split-window -e env). Same stamp path as _tum_borrow_create.
      local _gw _gh _sz="" envp
      _gw="$(_tm display-message -p -t "$pane" '#{pane_width}' 2>/dev/null)"
      _gh="$(_tm display-message -p -t "$pane" '#{pane_height}' 2>/dev/null)"
      case "$placed_side" in right|left) _sz="$_gw";; bottom|top) _sz="$_gh";; esac
      _tm kill-pane -t "$pane" 2>/dev/null || true
      local -a a=(split-window "${sflags[@]}" -F '#{pane_id}' -P -d -t "$host")
      [[ -n "$_sz" ]] && a+=(-l "$_sz")
      [[ -n "$cwd" ]] && a+=(-c "$cwd")
      for envp in "${enva[@]}"; do a+=(-e "$envp"); done
      a+=("$cmdstr")
      pane="$(_tm "${a[@]}")" || { _tum_err "tum borrow: interactive place split failed"; return 1; }
      _tum_exit_apply "$pane" "$exitv"
      if ! _tm display-message -p -t "$pane" '#{pane_id}' >/dev/null 2>&1; then
        echo "tum borrow: '$name' exited immediately after interactive place" >&2; return 1
      fi
      tum_state_init "$pane" "$name" "$host" "$home" "$slot" "" "defined" "" "" "$exitv"
      tum_state_set "$pane" position "$placed_side"
      tum_geom_capture "$pane"
      # geometry rework: focus lands on the placed pane (the point of placing it)
      _tm select-pane -t "$pane" 2>/dev/null || true
      # #29: too-small warning on the placed pane (min-size: then @tum-min-pane-size).
      local _eff=""; _eff="$(tum_defs_get min-size <<<"$parsed")"
      [[ -n "$_eff" ]] || _eff="$(_tm show-options -g -v @tum-min-pane-size 2>/dev/null || true)"
      if [[ -n "$_eff" ]] && ! _tum_min_size_check "$pane" "$_eff"; then
        local _h; _h="$(_tm display-message -p -t "$pane" '#{pane_height}' 2>/dev/null || echo "?")"
        printf 'tum borrow: %s pane is too small (%s rows < min %s)\n' "$name" "$_h" "$_eff" >&2
      fi
      _tum_result "$pane"
      ;;
    *)
      _tm kill-pane -t "$pane" 2>/dev/null || true
      _tum_preview_restore "$snap"
      return 1
      ;;
  esac
}

cmd_borrow() {                            # cmd_borrow [util|layout] [--owned] [--|--run <cmd...>] — resolve, then show/create
  _tum_reset_overrides
  # Options may appear before OR after the name (or --), so `tum borrow top --tag t`
  # works. --tag/--set/--position apply at create; -f loads a .util/.layout by path;
  # a bare file path auto-loads. --owned forces an owned instance (home=host),
  # --new forces a fresh instance (no reuse); `tum borrow --run <name>` (a defined utility) is a shorthand for --new. The first non-option token is the utility name.
  local name="" adhoc=0 owned=0 bg=0 sep="" picker=0 fresh=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help borrow; return $? ;;
      --owned) owned=1; shift ;;                # bind the instance to this host (home=host)
      --new) fresh=1; shift ;;                      # MERGE-3 (reconciled): force a fresh named instance (no reuse); --fresh/--__fresh removed
      --fresh|--__fresh) _tum_err "tum borrow: $1 is gone — use 'tum borrow --new <name>' or 'tum borrow --run <name>' to force a fresh named instance (MERGE-3)"; return 2 ;;
      --bg|--background|--hidden) bg=1; shift ;;  # adhoc: create hidden (parked), flip in later (issue 13; --hidden alias)
      -P|--picker) picker=1; shift ;;           # pop up .util/.layout from the config dir (+ a path arg)
      --name) [[ $# -ge 2 ]] || { _tum_err "tum borrow: --name needs a value"; return 2; }; name="$2"; shift 2 ;;
      -f|--profile) [[ $# -ge 2 ]] || { _tum_err "tum borrow: $1 needs a file"; return 2; }; _TUM_DEFFILE="$2"; shift 2 ;;
      -t|--tag|--slot) [[ $# -ge 2 ]] || { _tum_err "tum borrow: $1 needs a key"; return 2; }; _TUM_TAG="$2"; shift 2 ;;
      -s|--set) [[ $# -ge 2 ]] || { _tum_err "tum borrow: $1 needs key=value"; return 2; }; _TUM_SETS+="${_TUM_SETS:+$'\n'}$2"; shift 2 ;;
      -p|--position|--side) [[ $# -ge 2 ]] || { _tum_err "tum borrow: $1 needs right|left|top|bottom"; return 2; }; _TUM_OPT_POSITION="$2"; shift 2 ;;
      --check-size) _TUM_OPT_CHECK_SIZE=1; shift ;;          # #29: warn if the destination pane is below the minimum
      --check-minimum-size) _TUM_OPT_CHECK_MIN=1; shift ;;   # #29: refuse (exit non-zero) instead of warn
      --preview|-i|--interactive) _TUM_OPT_PREVIEW=1; shift ;;   # #28 + geometry rework: interactive placement (placeholder, place on Enter / cancel on Esc). --preview is the legacy alias; -i/--interactive is the name.
      --|--run) sep="$1"; shift; adhoc=1; break ;;
      *) [[ -z "$name" ]] && name="$1"; shift ;;
    esac
  done
  # F11: validate user-supplied slots / --set values before they are stamped
  # onto @tum-* options (reject control chars, ';', '=' that would corrupt the
  # scan or the public tum:field=value; string API).
  if [[ -n "${_TUM_TAG:-}" ]]; then
    _tum_valid_name "$_TUM_TAG" "slot (--tag)" || return $?
    # A3: an explicit --tag is a hard request, not a preference — if the tag is
    # already owned by another pane anywhere, refuse instead of silently
    # auto-assigning a different slot (the old fall-back behavior). A .util
    # file's `slot=` default still falls back (it is a hint, not a request).
    _tum_slot_is_taken "$_TUM_TAG" && {
      echo "tum borrow: --tag '$_TUM_TAG' is already in use by another utility" >&2
      return 1
    }
  fi
  if [[ -n "${_TUM_SETS:-}" ]]; then
    local _sline
    while IFS= read -r _sline; do
      [[ "$_sline" == *=* ]] || { _tum_err "tum borrow: --set needs key=value: $_sline"; return 2; }
      _tum_valid_name "${_sline#*=}" "set value" || return $?
    done <<<"$_TUM_SETS"
  fi
  # FEAT-3 (#3): --session <name> creates the utility directly in the NAMED
  # stash <name> — a new window in that session, @tum-host empty — like
  # --bg, but a user-named lot instead of the default hidden one. Flip it into a
  # host later with `tum flip <name>`. If a hidden instance already exists it is
  # reused in place (idempotent, same as --bg). --owned is refused (an owned
  # instance lives in the host's session, not a named lot); layouts are refused
  # (a layout is multiple panes — borrow without --session, then park members).
  if [[ -n "${_TUM_OPT_SESSION:-}" ]]; then
    (( owned )) && { _tum_err "tum borrow: --owned and --session are mutually exclusive (an owned instance lives in the host session)"; return 2; }
    tum_ensure_session "$_TUM_OPT_SESSION" \
      || { _tum_err "tum borrow: cannot create session $_TUM_OPT_SESSION"; return 1; }
    _TUM_POOL_SESSION="$_TUM_OPT_SESSION"
    bg=1   # route every create path through _tum_create_pooled (lands in the named lot)
  fi
  _TUM_OPT_BG="$bg"   # seen by _tum_adhoc_create / _tum_borrow_create: create in the pool directly
  if [[ $adhoc -eq 1 ]]; then              # adhoc: run the command after --/--run as a pool utility
    # MERGE-3: 'tum borrow --run <name>' (a single arg that names a DEFINED
    # utility, no explicit name before --run) creates a fresh NAMED instance
    # (no reuse) — a shorthand for 'tum borrow --new <name>'. (--fresh/--__fresh
    # were removed; --new is the fresh-instance flag.)
    # 'tum borrow -- <cmd...>' / '--run <cmd...>' (not a utility) is still adhoc.
    if [[ "$sep" == "--run" && $# -eq 1 && -z "$name" ]] && tum_defs_path "$1" >/dev/null 2>&1; then
      local host _fpane _fhome
      host="$(tum_current_pane)"; _fhome=""; (( owned )) && _fhome="$host"
      _fpane="$(_tum_borrow_create "$1" "$host" "$_fhome")" || return 1
      _tum_result "$_fpane"; return 0
    fi
    [[ $# -gt 0 ]] || { _tum_err "tum borrow: $sep needs a command"; return 2; }
    local host aname pane
    host="$(tum_current_pane)"
    # Honor an explicit name given before `--`/`--run` (e.g. `tum borrow myutil -- htop`
    # or `tum borrow myutil --run htop`); otherwise name the utility after the command's basename.
    aname="${name:-${1##*/}}"; aname="${aname:-adhoc}"
    _tum_valid_name "$aname" "adhoc name" || return $?
    local home=""; (( owned )) && home="$host"
    # --bg: _tum_adhoc_create (with _TUM_OPT_BG set) creates directly in the pool
    # (hidden session, @tum-host empty) — no host split, no flash, no tum_park.
    pane="$(_tum_adhoc_create "$host" "$home" "$aname" "$@")" || return 1
    _tum_result "$pane"; return 0
  fi
  # --picker: pop up every .util/.layout from the config dir (and, if a path arg
  # was given, from that directory too) and load the pick. `tum borrow --picker`
  # lists the config dir; `tum borrow --picker examples/` also lists examples/.
  # Honors the global -P/--picker too (so `tum -P borrow` works).
  if (( picker )) || (( ${_TUM_OPT_PICKER:-0} )); then
    local _ppath=""
    [[ -n "$name" && -d "$name" ]] && { _ppath="$name"; name=""; }
    local _pick
    _pick="$(_tum_pick_def_path "$_ppath")" || return 1
    [[ -n "$_pick" ]] || return 1
    _TUM_DEFFILE="$_pick"
    name="$(basename "$_TUM_DEFFILE")"; name="${name%.*}"
  fi
  if [[ -z "$name" ]]; then
    if [[ -n "$_TUM_DEFFILE" ]]; then       # -f given, no name: derive it from the file
      name="$(basename "$_TUM_DEFFILE")"; name="${name%.*}"
    else                                    # no -f, no name: chooser over all definitions
      name="$(_tum_pick_def)"
      [[ -z "$name" ]] && return 1
    fi
  fi
  if [[ -z "$_TUM_DEFFILE" ]] && [[ "$name" == *.util || "$name" == *.layout || -f "$name" ]]; then
    _TUM_DEFFILE="$name"; name="$(basename "$name")"; name="${name%.*}"
  fi
  _tum_valid_name "$name" "utility name" || return $?
  local host pane def home=""
  host="$(tum_current_pane)"
  (( owned )) && home="$host"
  def="${_TUM_DEFFILE:-$(tum_defs_path "$name" 2>/dev/null)}"
  if [[ -n "$def" && "$def" == *.layout ]]; then
    [[ -n "$_TUM_OPT_POSITION" ]] && { _tum_err "tum borrow: --position applies to utilities, not layouts"; return 2; }
    (( ${_TUM_OPT_PREVIEW:-0} )) && { _tum_err "tum borrow: --preview applies to utilities, not layouts"; return 2; }
    [[ -n "$_TUM_SETS" ]] && echo "tum borrow: warning — --set ignored for layouts" >&2
    pane="$(_tum_borrow_layout "$name" "$host" "$home")" || return 1    # group slot
  else
    if (( ${_TUM_OPT_PREVIEW:-0} )); then        # #28: interactive placeholder preview (always create, no reuse)
      pane="$(_tum_borrow_preview "$name" "$host" "$home")" || return 1
    elif (( owned )) || (( fresh )); then        # --owned (home=host) or --new (fresh pool instance): always create, no reuse
      pane="$(_tum_borrow_create "$name" "$host" "$home")" || return 1
    else
      local _res _act _rpane
      _res="$(tum_resolve "$name")"; _act="${_res%%$'\t'*}"; _rpane="${_res#*$'\t'}"
      case "$_act" in
        none)   pane="$_rpane" ;;
        show)   [[ -z "$_rpane" ]] && return 1
                (( bg )) || _tum_borrow_show "$_rpane" "$host"   # --bg: leave the hidden instance hidden
                pane="$_rpane" ;;
        create) pane="$(_tum_borrow_create "$name" "$host" "$home")" || return 1 ;;
        *) _tum_err "tum borrow: resolution failed"; return 1 ;;
      esac
    fi
  fi
  # --bg/--background/--hidden: the pane is created directly in the pool (hidden
  # session, @tum-host empty) by _tum_borrow_create, or a reused hidden instance
  # is left hidden — no host split, no flash, no tum_park. Layouts are rejected
  # (a layout is multiple panes — borrow without --bg, then park members individually).
  if (( bg )); then
    if [[ -n "$def" && "$def" == *.layout ]]; then
      _tum_err "tum borrow: --bg does not apply to layouts (a layout is multiple panes)"; return 2
    fi
  fi
  _tum_result "$pane"
}
