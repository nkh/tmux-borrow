# lib/core.sh — tum core module (#51): every shared helper, global,
# the command registry, and the tum() dispatcher. Sourced by bin/tum
# BEFORE the per-command modules. Defining these functions runs nothing;
# the final dispatch lives in bin/tum.
# This file is mechanically extracted from the original monolithic bin/tum;
# function bodies are byte-for-byte identical to that history.

# ─── global options (0.9.0) ───────────────────────────────────────────────────
# Parsed once at the dispatcher top into these globals; commands read them
# instead of carrying their own --position/--no-popup/... case blocks. Reset on
# every tum() entry so repeated calls in one shell (tests, sourcing) don't leak.
_tum_reset_globals() {
  _TUM_OPT_POSITION="${_TUM_DEF_POSITION:-}"
  _TUM_OPT_NO_POPUP="${_TUM_DEF_NO_POPUP:-0}"
  _TUM_OPT_POPUP_SIZE="${_TUM_DEF_POPUP_SIZE:-}"
  _TUM_OPT_PICKER="${_TUM_DEF_PICKER:-0}"
  _TUM_OPT_SESSION="${_TUM_DEF_SESSION:-}"
  _TUM_OPT_COLOR="${_TUM_DEF_COLOR:-auto}"
  _TUM_OPT_DRY_RUN="${_TUM_DEF_DRY_RUN:-0}"
  _TUM_OPT_VERBOSE="${_TUM_DEF_VERBOSE:-0}"
  # geometry rework: --strict (force restore) / --interactive (placement) are
  # per-call only — no env default, reset on every tum() entry.
  _TUM_OPT_STRICT="${_TUM_DEF_STRICT:-0}"
  _TUM_OPT_INTERACTIVE="${_TUM_DEF_INTERACTIVE:-0}"
  # @tum-verbose (config file) is the persistent form of -v: if neither -v nor
  # the env default set it, honor the config option (on|1).
  if ! (( ${_TUM_OPT_VERBOSE:-0} )); then
    case "$(_tm show-options -g -v @tum-verbose 2>/dev/null || true)" in
      on|1) _TUM_OPT_VERBOSE=1 ;;
    esac
  fi
  _TUM_OPT_JSON="${_TUM_DEF_JSON:-0}"
  _TUM_OPT_PANE="${_TUM_DEF_PANE:-}"        # C2: --pane <id> override, per-call (no env default)
  _TUM_OPT_BG="${_TUM_DEF_BG:-0}"           # --bg: create directly in the pool (hidden session)
  _TUM_OPT_POPUP="${_TUM_DEF_POPUP:-0}"     # --popup: surface errors in a tmux display-popup
  _TUM_POOL_SESSION=""                      # FEAT-3: --session on borrow → create in this named lot (per-call)
}
# Capture env-inherited defaults ONCE at source time (F6): a value exported into
# the environment before tum is sourced (e.g. `_TUM_OPT_DRY_RUN=1 tum ...`) is
# preserved across _tum_reset_globals, so the env escape hatch works AND per-call
# --flags still reset cleanly on the next tum() entry (no inter-call leak).
_TUM_DEF_POSITION="${_TUM_OPT_POSITION:-}"
_TUM_DEF_NO_POPUP="${_TUM_OPT_NO_POPUP:-0}"
_TUM_DEF_POPUP_SIZE="${_TUM_OPT_POPUP_SIZE:-}"
_TUM_DEF_PICKER="${_TUM_OPT_PICKER:-0}"
_TUM_DEF_SESSION="${_TUM_OPT_SESSION:-}"
_TUM_DEF_STRICT="${_TUM_OPT_STRICT:-0}"
_TUM_DEF_INTERACTIVE="${_TUM_OPT_INTERACTIVE:-0}"
_TUM_DEF_COLOR="${_TUM_OPT_COLOR:-auto}"
_TUM_DEF_DRY_RUN="${_TUM_DEF_DRY_RUN:-0}"
_TUM_DEF_VERBOSE="${_TUM_OPT_VERBOSE:-0}"
_TUM_DEF_JSON="${_TUM_OPT_JSON:-0}"
_TUM_DEF_PANE=""                            # C2: --pane is per-call only; no env-inherited default
_TUM_DEF_BG="${_TUM_OPT_BG:-0}"
_TUM_DEF_POPUP="${_TUM_OPT_POPUP:-0}"
_tum_reset_globals

# _tum_err <message> — emit an error per the verbosity policy. Most tum commands
# run via tmux key bindings where stderr is lost, so the default is SILENT: the
# exit code is the signal, not a message nobody sees. --verbose/-v (or the
# @tum-verbose config) prints to stderr; --popup (or already inside a
# display-popup, TUM_IN_POPUP=1) shows the message in a tmux display-popup so a
# binding-triggered error is visible. Used by every command's error paths.
_tum_err() {
  local msg="$1" verbose=${_TUM_OPT_VERBOSE:-0}
  # re-read @tum-verbose live: the option may be set on the server AFTER
  # _tum_reset_globals ran at source time (the test harness does this), and calls
  # directly into cmd_* (not via the tum entry) would otherwise see a stale 0.
  (( verbose )) || case "$(_tm show-options -g -v @tum-verbose 2>/dev/null || true)" in on|1) verbose=1 ;; esac
  if (( verbose )) || [[ -n "${TUM_IN_POPUP:-}" ]]; then
    printf '%s\n' "$msg" >&2
  elif (( ${_TUM_OPT_POPUP:-0} )); then
    local tmp sz W H rc
    tmp="$(mktemp)"; printf '%s\n' "$msg" > "$tmp"
    sz="$(_tum_popup_size)"; W="${sz%%x*}"; H="${sz#*x}"
    # FEAT-2: pass W/H as-is — cells (100x40) and percent (80%x60%) both work.
    _tm display-popup -E -w "$W" -h "$H" "cat '$tmp'; printf '\\nPress Enter to close: '; read -r" 2>/dev/null
    rc=$?; rm -f "$tmp"
    (( rc )) && printf '%s\n' "$msg" >&2   # popup unavailable (headless) -> stderr fallback
  fi
}

# _tum_say <fmt> [args...] — print a success confirmation to stdout only when
# narration is on. SILENT-1: scripts that want the confirmation pass -v.
_tum_say() { local fmt="$1"; shift; _tum_verbose_p && printf "$fmt" "$@"; }

# _tum_parse_global_opts "$@" -> strip leading global options, store in
# _TUM_OPT_* globals, leave the rest (command + its args) in _TUM_GOPT_REST[].
# Only LEADING globals (before the command token) are consumed here; options
# after the command stay with it until per-command handlers migrate to read the
# globals (later roadmap steps). Returns 2 with a message on a missing value.
_tum_parse_global_opts() {
  _TUM_GOPT_REST=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--position)
        [[ $# -ge 2 ]] || { _tum_err "tum: --position needs a side"; return 2; }
        _TUM_OPT_POSITION="$2"; shift 2 ;;
      --no-popup)    _TUM_OPT_NO_POPUP=1; shift ;;
      --popup)       _TUM_OPT_POPUP=1; shift ;;   # surface errors in a tmux display-popup (binding-friendly)
      --popup-size)
        [[ $# -ge 2 ]] || { _tum_err "tum: --popup-size needs WxH"; return 2; }
        _TUM_OPT_POPUP_SIZE="$2"; shift 2 ;;
      -P|--picker)   _TUM_OPT_PICKER=1; shift ;;
      --session)
        [[ $# -ge 2 ]] || { _tum_err "tum: --session needs a name"; return 2; }
        _tum_valid_name "$2" "session" || return $?
        _TUM_OPT_SESSION="$2"; shift 2 ;;
      --pane)                          # FEAT-4: --pane <index> in the current window (resolved in dispatch)
        [[ $# -ge 2 ]] || { _tum_err "tum: --pane needs a pane index (0,1,2…)"; return 2; }
        [[ "$2" =~ ^[0-9]+$ ]] || { _tum_err "tum: --pane needs a pane index (0,1,2…), got '$2' (use --pane-id %N for a tmux pane id)"; return 2; }
        _TUM_OPT_PANE="$2"; shift 2 ;;
      --pane-id)                       # FEAT-4: --pane-id <id> (a tmux pane id like %5)
        [[ $# -ge 2 ]] || { _tum_err "tum: --pane-id needs a pane id like %5"; return 2; }
        [[ "$2" =~ ^%[0-9]+$ ]] || { _tum_err "tum: --pane-id needs a pane id like %5 (got '$2')"; return 2; }
        _TUM_OPT_PANE="$2"; shift 2 ;;
      --color)       _TUM_OPT_COLOR=always; shift ;;    # issue 5: bare --color = always
      --color=*)     _TUM_OPT_COLOR="${1#--color=}"; shift ;;  # --color=always|auto|never
      -v|--verbose)  _TUM_OPT_VERBOSE=1; shift ;;    # D1: narrate (print the result id even at a tty)
      --json)        _TUM_OPT_JSON=1; shift ;;        # D1: structured output for scripts
      -d|--dry-run)    _TUM_OPT_DRY_RUN=1; shift ;;
      *)             _TUM_GOPT_REST+=("$1"); shift; break ;;   # F1: first non-global token = command; stop stripping
    esac
  done
  # drain the remainder verbatim — per-command options after the command token
  # stay with the command for its own parser (e.g. `tum borrow top --position left`).
  while [[ $# -gt 0 ]]; do _TUM_GOPT_REST+=("$1"); shift; done
}

# _tum_getopt <spec> "$@" — per-command option parser (0.9.0 helper).
# <spec> is a space-separated list of entries: <long>[:<short>][:arg] where :arg
# marks a value-taking option. Sets _TUM_GO_FLAG[<long>]=1 for flags and
# _TUM_GO_VAL[<long>]=<value> for value options; positional args go to
# _TUM_GO_ARGS[]. Returns 2 on an unknown option. Example:
#   _tum_getopt "new:n:arg session:s:arg orphans::0 all::0" "$@"
_tum_getopt() {
  local spec="$1"; shift
  declare -gA _TUM_GO_FLAG=() _TUM_GO_VAL=()
  _TUM_GO_ARGS=()
  local -A short=()
  local e long shortk hasarg
  for e in $spec; do
    long="${e%%:*}"; hasarg=0; shortk=''
    [[ "$e" == *:* ]] && { local rest="${e#*:}"; [[ "$rest" == *:* ]] && { shortk="${rest%%:*}"; rest="${rest#*:}"; }; [[ "${rest:-}" == arg ]] && hasarg=1; }
    [[ -n "${shortk:-}" ]] && short["$shortk"]="$long"
  done
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --) shift; while [[ $# -gt 0 ]]; do _TUM_GO_ARGS+=("$1"); shift; done; break ;;
      --*) long="${1#--}"; hasarg=0
        # look up hasarg from spec
        for e in $spec; do [[ "$e" == "$long":* || "$e" == "$long" ]] && { [[ "$e" == *:arg ]] && hasarg=1; break; } done
        if [[ $hasarg -eq 1 ]]; then
          [[ $# -ge 2 ]] || { _tum_err "tum: $1 needs a value"; return 2; }
          _TUM_GO_VAL["$long"]="$2"; shift 2
        else _TUM_GO_FLAG["$long"]=1; shift; fi ;;
      -[a-zA-Z]) local k="${1#-}"; long="${short[$k]:-}"
        [[ -n "$long" ]] || { _tum_err "tum: unknown option '$1'"; return 2; }
        hasarg=0
        for e in $spec; do [[ "$e" == "$long":* || "$e" == "$long" ]] && { [[ "$e" == *:arg ]] && hasarg=1; break; } done
        if [[ $hasarg -eq 1 ]]; then
          [[ $# -ge 2 ]] || { _tum_err "tum: $1 needs a value"; return 2; }
          _TUM_GO_VAL["$long"]="$2"; shift 2
        else _TUM_GO_FLAG["$long"]=1; shift; fi ;;
      *) _TUM_GO_ARGS+=("$1"); shift ;;
    esac
  done
}

# _tum_valid_name <value> <label> -> 0 if the value is safe to store as a @tum-*
# option or use as a target/slot/session token (F11). Rejects control chars
# (incl. the unit separator _tum_scan_record splits on, and tab/newline) and the
# ';'/'=' that would corrupt the public `tum:field=value;` string API that
# tum_state_field parses. Empty is allowed (means "unset"). Returns 2 with a
# message on rejection so callers can abort before stamping the pane.
_tum_valid_name() {
  local v="$1" lbl="${2:-name}"
  [[ -z "$v" ]] && return 0
  if [[ "$v" == *[[:cntrl:]]* ]] || [[ "$v" == *$'\x1f'* ]] || [[ "$v" == *';'* ]] || [[ "$v" == *'='* ]]; then
    echo "tum: invalid $lbl (rejected control/';'/'=' characters): $v" >&2
    return 2
  fi
  return 0
}

# _tum_target_resolve <token> — resolve a target token to a pane id (0.9.0).
# A token is a utility name, a `ns:util` pair, or a glob. A pane's full name is
# `<namespace>:<util>` (namespace = the part of @tum-layout before the first ':',
# e.g. `dev` from `dev:` or `dev:grp3`); a pane with no layout is just `<util>`.
# Matching uses _tum_name_matches (see above). Returns the pane id on stdout,
# exit 0 on unique match; exit 1 on no match; exit 2 on ambiguous (picker).
_tum_target_resolve() {
  local token="$1" id util layout ns name
  local -a hits=()
  while IFS=$'\t' read -r id util layout; do
    [[ -n "$util" ]] || continue
    ns="${layout%%:*}"
    if [[ -n "$ns" ]]; then name="$ns:$util"; else name="$util"; fi
    _tum_name_matches "$token" "$name" && hits+=("$id")
  done < <(_tm list-panes -a -F $'#{pane_id}\t#{@tum-util}\t#{@tum-layout}' 2>/dev/null)
  case "${#hits[@]}" in
    0) return 1 ;;
    1) printf '%s\n' "${hits[0]}"; return 0 ;;
    *) for id in "${hits[@]}"; do printf '%s\n' "$id"; done; return 2 ;;   # ambiguous — caller invokes the picker (issue 11)
  esac
}

# ─── cmdtrie: prefix command resolver (0.9.0, extractable) ───────────────────
# A small name-only trie. tum keeps its own name->function table (cmd_<name>);
# the trie resolves a prefix to one of:
#   OK <name>      — unique match
#   AMBIG <a> <b>..— ambiguous, caller prints the list
#   NONE           — no match
# Options are filtered out before the trie sees the command token. No commands
# are hidden from prefix resolution. Help stays hand-written; the trie is for
# dispatch only. License: GPL3 or Artistic 2, same as tum.
_TUM_CMDS=()
_tum_cmd_register() {
  local c="$1" existing
  for existing in "${_TUM_CMDS[@]:-}"; do [[ "$existing" == "$c" ]] && return 0; done
  _TUM_CMDS+=("$c")
}
_tum_cmd_list() { local c; for c in "${_TUM_CMDS[@]:-}"; do printf '%s\n' "$c"; done; }
# _tum_cmd_resolve <prefix> -> echoes "OK <name>" | "AMBIG a b ..." | "NONE"
# return 0 on unique, 2 on ambiguous, 1 on none. An EXACT match wins even when
# the token is also a prefix of another command (e.g. `pop` vs `popup`); only
# when there is no exact match does prefix resolution apply.
_tum_cmd_resolve() {
  local p="${1:-}" c
  local -a hits=()
  [[ -z "$p" ]] && { printf 'NONE\n'; return 1; }
  for c in "${_TUM_CMDS[@]:-}"; do [[ "$c" == "$p" ]] && { printf 'OK %s\n' "$c"; return 0; }; done
  for c in "${_TUM_CMDS[@]:-}"; do [[ "$c" == "$p"* ]] && hits+=("$c"); done
  case "${#hits[@]}" in
    0) printf 'NONE\n'; return 1 ;;
    1) printf 'OK %s\n' "${hits[0]}"; return 0 ;;
    *) printf 'AMBIG'; printf ' %s' "${hits[@]}"; printf '\n'; return 2 ;;
  esac
}
# Register every implemented command. New commands (complete/save) add
# their own _tum_cmd_register line when they land.
for _c in adopt bindings borrow break check close complete config create \
          flip hide install list ls move pop position push query remove restore save select status swap tag toggle; do
  _tum_cmd_register "$_c"
done
unset _c

# ─── dispatcher & help ───────────────────────────────────────────────────────
tum() {                                   # entry point / dispatcher
  _tum_reset_globals
  _tum_config_autoload                    # read ~/.config/tum/config once per server (hidden-session, etc.)
  # @tum-color config (issue 5) overrides the env default; a --color flag below wins.
  local _cfgc; _cfgc="$(_tm show-options -g -v @tum-color 2>/dev/null)" 2>/dev/null
  [[ -n "$_cfgc" ]] && _TUM_OPT_COLOR="$_cfgc"
  # Leading global flags -f/--profile <file>: strip them here and re-inject as
  # per-command flags so `tum -f file borrow X` and `tum borrow -f file X` reach
  # cmd_borrow identically. This is why `tum --profile file` (no command) no
  # longer reports "unknown command '--profile'" — it falls through to help.
  local -a pre=()
  while [[ "${1:-}" == -f || "${1:-}" == --profile ]]; do
    [[ $# -ge 2 ]] || { _tum_err "tum: $1 needs a file"; return 2; }
    pre+=("$1" "$2"); shift 2
  done
  # Leading 0.9.0 global options (--position/--no-popup/--popup-size/--picker/
  # --session/--color/--dry-run): consume into _TUM_OPT_* globals. Only leading
  # globals are stripped here; options after the command stay with it until the
  # per-command handlers migrate to read the globals.
  _tum_parse_global_opts "$@" || return $?
  set -- "${_TUM_GOPT_REST[@]}"
  local cmd="${1:-}"; [[ $# -gt 0 ]] && shift
  [[ ${#pre[@]} -gt 0 ]] && set -- "${pre[@]}" "$@"
  # F2: a leading --position is re-injected as a per-command arg for the commands
  # that accept it (borrow/complete/new), mirroring the -f/--profile re-injection
  # above. _tum_reset_overrides then wipes _TUM_OPT_POSITION to its env default
  # and the per-command parser re-sets it from this arg, so the leading form
  # (`tum --position left borrow top`), the trailing form (`tum borrow top
  # --position left`), and direct cmd_* calls all flow through ONE variable with
  # no cross-call leak (analysis F1/F2).
  if [[ -n "${_TUM_OPT_POSITION:-}" ]]; then
    case "$cmd" in
      borrow|complete|new) set -- "$@" --position "$_TUM_OPT_POSITION" ;;
    esac
  fi
  # -h/--help/empty -> command index. The clean-up alias is kept as a special
  # case (hyphenated, not a trie token). Everything else resolves through the
  # cmdtrie: a unique shortest prefix dispatches; an ambiguous prefix lists the
  # candidates; no match is an unknown command.
  case "$cmd" in
    help)
      # `tum help [command]` shortcut (Step 23): bare -> command index;
      # `tum help <cmd>` -> tum_help <cmd> (same as `tum <cmd> --help`). The
      # target may be a unique prefix; an unknown/ambiguous target errors.
      if [[ $# -eq 0 ]]; then tum_help_default; return $?; fi
      local hres hname
      hres="$(_tum_cmd_resolve "$1")"
      case "$hres" in
        OK\ *)    hname="${hres#OK }"; tum_help "$hname"; return $? ;;
        AMBIG\ *) printf "tum help: '%s' is ambiguous — %s\n" "$1" "${hres#AMBIG }" >&2; return 2 ;;
        NONE)     printf "tum help: unknown command '%s' (try 'tum --help')\n" "$1" >&2; return 2 ;;
      esac ;;
    -V|--version)
      # Top-level only. Extra args are ignored. `tum borrow -V` is NOT caught
      # here (cmd=borrow) and errors in cmd_borrow, per spec.
      printf '%s\n' "$TUM_VERSION"; return 0 ;;
    --all-commands)
      # issue 4: the full command index, ignoring @tum-common-commands.
      tum_help_default --all; return $? ;;
    -h|--help|"")
      if [[ ${#pre[@]} -gt 0 ]]; then
        printf 'tum: -f/--profile given but no command — try: tum %s borrow\n' "${pre[*]}" >&2
      fi
      tum_help_default ;;
    *)
      local res name
      res="$(_tum_cmd_resolve "$cmd")"; local rc=$?
      case "$res" in
        OK\ *)
          name="${res#OK }"
          # ── position-independent global options (FEAT-3 / issue #3) ─────────
          # Global options may appear before OR after the command token:
          #   `tum --session X borrow top` == `tum borrow top --session X`
          # One pass strips the recognized GLOBAL flags out of "$@" into their
          # _TUM_OPT_* globals and leaves the per-command options + positionals
          # for the command's own parser. A literal `--` ends option processing
          # — everything after it is kept verbatim (so `tum borrow -- htop
          # --session X` hands "--session X" to the adhoc command, not to tum).
          # Command-owned flags are NOT touched here: --popup (bindings),
          # --picker (close/select/swap), --json (save), --position
          # (borrow/complete/new — a leading --position is re-injected above).
          local _SESSION_ACCEPT="adopt borrow complete create flip hide move pop position query restore swap toggle close"
          local _PANE_ACCEPT="adopt flip hide move push pop break position tag close"
          local _pa=("$@") _pi=0 _rest=() _dd=0 _tok _sv
          while (( _pi < ${#_pa[@]} )); do
            _tok="${_pa[_pi]}"
            if (( _dd )); then _rest+=("$_tok"); _pi=$((_pi+1)); continue; fi
            case "$_tok" in
              --)               _rest+=("--"); _dd=1; _pi=$((_pi+1)) ;;
              --session)
                (( _pi+1 < ${#_pa[@]} )) || { printf 'tum %s: --session needs a name\n' "$name" >&2; return 2; }
                _sv="${_pa[_pi+1]}"; _tum_valid_name "$_sv" "session" || return $?
                _TUM_OPT_SESSION="$_sv"; _pi=$((_pi+2)) ;;
              --pane)
                (( _pi+1 < ${#_pa[@]} )) || { printf 'tum %s: --pane needs a pane index (0,1,2…)\n' "$name" >&2; return 2; }
                _sv="${_pa[_pi+1]}"
                [[ "$_sv" =~ ^[0-9]+$ ]] || { printf 'tum %s: --pane needs a pane index (0,1,2…), got %s (use --pane-id %%N for a tmux pane id)\n' "$name" "$_sv" >&2; return 2; }
                _TUM_OPT_PANE="$_sv"; _pi=$((_pi+2)) ;;
              --pane-id)
                (( _pi+1 < ${#_pa[@]} )) || { printf 'tum %s: --pane-id needs a pane id like %%5\n' "$name" >&2; return 2; }
                _sv="${_pa[_pi+1]}"
                [[ "$_sv" =~ ^%[0-9]+$ ]] || { printf 'tum %s: --pane-id needs a pane id like %%5 (got %s)\n' "$name" "$_sv" >&2; return 2; }
                _TUM_OPT_PANE="$_sv"; _pi=$((_pi+2)) ;;
              --popup-size)
                (( _pi+1 < ${#_pa[@]} )) || { printf 'tum %s: --popup-size needs WxH\n' "$name" >&2; return 2; }
                _TUM_OPT_POPUP_SIZE="${_pa[_pi+1]}"; _pi=$((_pi+2)) ;;
              --no-popup)       _TUM_OPT_NO_POPUP=1; _pi=$((_pi+1)) ;;
              --color)          _TUM_OPT_COLOR=always; _pi=$((_pi+1)) ;;
              --color=*)        _TUM_OPT_COLOR="${_tok#--color=}"; _pi=$((_pi+1)) ;;
              -v|--verbose)     _TUM_OPT_VERBOSE=1; _pi=$((_pi+1)) ;;
              -d|--dry-run)     _TUM_OPT_DRY_RUN=1; _pi=$((_pi+1)) ;;
              *)                _rest+=("$_tok"); _pi=$((_pi+1)) ;;
            esac
          done
          set -- "${_rest[@]}"
          # --session accept-list + ensure the lot exists. The pane commands
          # (plus adopt/close/restore) accept it; everything else rejects with
          # the standard message. `toggle` is rejected everywhere (ambiguous with
          # the tum-toggle-* lots). borrow/adopt/complete do their own placement;
          # the move commands (flip/toggle/swap/pop/position/restore) only need
          # the session to exist — they scan every managed pane, including parked
          # ones in OTHER lots, so they do NOT re-scope to one session (see the
          # scoping note in tum-session.7).
          if [[ -n "${_TUM_OPT_SESSION:-}" ]]; then
            local _acc=0 _w
            for _w in $_SESSION_ACCEPT; do [[ "$name" == "$_w" ]] && _acc=1; done
            (( _acc )) || { printf 'tum %s: --session is not supported\n' "$name" >&2; _tum_clr_session_opts; return 2; }
            [[ "$_TUM_OPT_SESSION" == "toggle" ]] \
              && { printf 'tum %s: --session toggle is not allowed (ambiguous with the tum-toggle-* lots)\n' "$name" >&2; _tum_clr_session_opts; return 2; }
            case "$name" in
              flip|toggle|swap|pop|position|restore)
                tum_ensure_session "$_TUM_OPT_SESSION" \
                  || { printf 'tum %s: cannot create session %s\n' "$name" "$_TUM_OPT_SESSION" >&2; _tum_clr_session_opts; return 1; } ;;
            esac
          fi
          # --pane accept-list + format check (parity with the pre-strip rule):
          # only flip/push/pop/break/position/tag/close read --pane.
          # --pane accept-list + resolve. --pane <index> (a bare number) is
          # resolved to the pane id at that index in the current window via
          # list-panes; --pane-id <id> (%N) is already an id. After this, every
          # --pane-aware handler reads the resolved id from _TUM_OPT_PANE.
          if [[ -n "${_TUM_OPT_PANE:-}" ]]; then
            local _pacc=0 _w
            for _w in $_PANE_ACCEPT; do [[ "$name" == "$_w" ]] && _pacc=1; done
            (( _pacc )) || { printf 'tum %s: --pane is not supported\n' "$name" >&2; _tum_clr_session_opts; return 2; }
            if [[ "${_TUM_OPT_PANE}" =~ ^[0-9]+$ ]]; then
              local _rid; _rid="$(_tum_pane_resolve_index "$_TUM_OPT_PANE")" \
                || { _tum_clr_session_opts; return 2; }
              _TUM_OPT_PANE="$_rid"
            elif [[ "${_TUM_OPT_PANE}" =~ ^%[0-9]+$ ]]; then
              :   # --pane-id: already an id
            else
              printf 'tum %s: --pane needs a pane index (0,1,2…) or --pane-id a pane id like %%5 (got "%s")\n' "$name" "$_TUM_OPT_PANE" >&2
              _tum_clr_session_opts; return 2
            fi
          fi
          if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then tum_help "$name"; local _hrc=$?; _tum_clr_session_opts; return $_hrc; fi
          if declare -F "cmd_$name" >/dev/null; then "cmd_$name" "$@"; local _rc=$?; _tum_clr_session_opts; return $_rc
          else printf 'tum %s: not implemented in this build phase\n' "$name" >&2; _tum_clr_session_opts; return 2; fi ;;
        AMBIG\ *)
          printf "tum: '%s' is ambiguous — %s\n" "$cmd" "${res#AMBIG }" >&2
          printf "  (use a longer prefix; e.g. 'tum %s …')\n" "${cmd}a" >&2
          return 2 ;;
        NONE)
          printf "tum: unknown command '%s' (try 'tum --help')\n" "$cmd" >&2; return 2 ;;
      esac ;;
  esac
}

_tum_manpath() {                          # _tum_manpath <basename> -> path to a man/*.md help source
  # Lookup order: an explicit TUM_MAN_DIR override, the installed data dir
  # ($PREFIX/share/tum/man, populated by `make install`), then the source tree
  # ($_TUM_ROOT/man, used when running straight out of the checkout). The .md
  # files are the help framework's source of truth; the rendered .1/.5 roff is
  # only for `man tum-<cmd>`.
  local b="$1"
  if [[ -n "${TUM_MAN_DIR:-}" && -f "${TUM_MAN_DIR}/$b" ]]; then printf '%s/%s\n' "$TUM_MAN_DIR" "$b"
  elif [[ -f "$_TUM_ROOT/share/tum/man/$b" ]]; then printf '%s/share/tum/man/%s\n' "$_TUM_ROOT" "$b"
  else printf '%s/man/%s\n' "$_TUM_ROOT" "$b"; fi
}

_tum_common_commands() {                   # echo the visible command set (issue 4)
  # @tum-common-commands (comma-separated) filters the no-args index + completion.
  # Unset -> every registered command (the default is "all").
  local cfg c
  cfg="$(_tm show-options -g -v @tum-common-commands 2>/dev/null)" 2>/dev/null
  if [[ -n "$cfg" ]]; then
    cfg="${cfg//,/ }"
    for c in $cfg; do printf '%s\n' "$c"; done
  else
    _tum_cmd_list
  fi
}
tum_help_default() {                      # `tum` / `tum --help` -> command index
  local all=0
  [[ "${1:-}" == "--all" ]] && all=1
  local md out line
  md="$(_tum_manpath tum.1.md)"
  out=""
  if [[ -f "$md" ]]; then
    # Pull each `**tum <cmd>**` bullet out of the COMMANDS section and print a
    # one-sentence blurb per command. A bullet's description can wrap across
    # several indented lines (e.g. `tum move`, `tum query`); joining them and
    # taking the first sentence avoids a blurb that ends mid-clause on a comma.
    # A bullet may name two commands (`push` / `pop`). `**` bold markers are
    # stripped so the plain-text index reads cleanly.
    out="$(awk '
      function firstsent(t,   q){ q=index(t,". "); return (q>0)?substr(t,1,q):t }
      function emitblock(b,desc,   c,n,p,i,dd){ gsub(/\*\*/,"",desc); dd=firstsent(desc)
        n=split(b,p,/\*\*tum /); for(i=2;i<=n;i++){ c=p[i]; sub(/\*\*.*/,"",c)
          if(c!="" && !(c in seen)){ seen[c]=1; printf "tum %-11s %s\n", c, dd } } }
      /^## COMMANDS/{ inc=1; next }
      /^## / && inc { inc=0; next }
      inc && /^- /{ if(b!="") emitblock(b,desc); b=$0; desc=""; next }
      inc && b!="" && /^[[:space:]]+/{ line=$0; sub(/^[[:space:]]+/,"",line)
        desc=(desc==""?line:desc" "line); next }
      inc && b!="" { emitblock(b,desc); b="" }
      END { if(inc && b!="") emitblock(b,desc) }
    ' "$md")"
  fi
  if [[ -z "$out" ]]; then
    out='tum bindings    List the tum bindings registered on this server (live); --reference: the suggested keymap.
tum borrow      Attach a utility (or layout) beside the host pane.
tum break       Promote a borrowed pane to a standalone window.
tum check       List orphans; --cleanup re-homes them, --dead kills exited panes.
tum close       Close borrowed panes via a picker; --all/--orphans.
tum complete    Idempotently ensure a utility is shown.
tum config      List, get, or set @tum-* options.
tum flip        Hide or show the thing bound to a slot.
tum install     Copy a .layout/.util file into the data dir (FEAT-3).
tum help        Show a command synopsis, or this index.
tum adopt       Adopt the current pane as a utility.
tum list        List installed layouts + utils (FEAT-3).
tum ls          List every utility pane with its state.
tum pop         Reattach the top of the LIFO stack.
tum position    Reposition a shown pane to a new side.
tum push        Detach the focused pane onto the LIFO stack.
tum remove      Remove an installed layout/util by name (FEAT-3).
tum restore     Rebuild panes from a 'tum save --window' snapshot.
tum save        Snapshot every managed pane (flat) or a window tree (--window).
tum select      Switch focus to a pane (slot|regex|picker).
tum status      Emit status-bar glyphs for host/borrowed/orphan.
tum swap        Exchange the focused utility with a hidden one.
tum tag         Retag a borrowed pane to a new flip slot.
tum toggle      One-key side-pane: hide, show, or create.'
  fi
  # issue 4: when @tum-common-commands is set, filter the index to that subset.
  # Unset -> the default is ALL (no filter, so special entries like `help` stay).
  if (( ! all )); then
    local _cccfg; _cccfg="$(_tm show-options -g -v @tum-common-commands 2>/dev/null)" 2>/dev/null
    if [[ -n "$_cccfg" ]]; then
      local -A keep=() cc
      while IFS= read -r cc; do [[ -n "$cc" ]] && keep["$cc"]=1; done < <(_tum_common_commands)
      local filtered="" line
      while IFS= read -r line; do
        cc="$(awk '{print $2}' <<<"$line")"
        [[ -n "${keep[$cc]:-}" ]] && filtered+="$line"$'\n'
      done <<<"$out"
      out="${filtered%$'\n'}"
    fi
  fi
  printf '%s\n' "$out"
}

tum_help() {                              # tum_help <cmd> -> SYNOPSIS + EXAMPLES
  local cmd="$1" md
  md="$(_tum_manpath "tum-$cmd.1.md")"
  if [[ -f "$md" ]]; then
    awk '
      /^## SYNOPSIS/{ s=1; print "SYNOPSIS"; next }
      /^## EXAMPLES/{ s=2; print ""; print "EXAMPLES"; next }
      /^## /{ s=0 }
      s==1||s==2 {
        if($0 ~ /^```$/) next
        gsub(/\*\*/, ""); gsub(/\*/, "")          # strip **bold** / *ital* markers
        gsub(/\\\[/, "["); gsub(/\\\]/, "]")      # unescape pandoc \[ \]
        print
      }
    ' "$md"
  else
    printf 'tum %s — (no manpage yet; see man/tum-%s.1.md)\n' "$cmd" "$cmd"
  fi
}

# ─── defs: flat key:value .util/.layout parser ───────────────────────────────
_TUM_DEF_SPECIAL=(command args cwd slot input use-process-env layout_id focus exit min-size restore-policy tags description)
_tum_defs_is_special() { local k="$1" s; for s in "${_TUM_DEF_SPECIAL[@]}"; do [[ $k == "$s" ]] && return 0; done; return 1; }

tum_defs_parse() {                        # tum_defs_parse <file> -> parsed rep on stdout
  local file="$1" raw key value is_layout=0
  [[ -f "$file" ]] || { _tum_err "tum_defs_parse: no such file: $file"; return 1; }
  [[ "$file" == *.layout ]] && is_layout=1
  while IFS= read -r raw || [[ -n "$raw" ]]; do
    [[ $raw =~ ^[[:space:]]*$ ]] && continue
    [[ $raw =~ ^[[:space:]]*# ]] && continue            # full-line comment
    raw="${raw%%[[:space:]]#*}"                          # strip inline (# preceded by ws)
    raw="${raw%"${raw##*[![:space:]]}"}"                 # rstrip
    [[ $raw =~ ^[[:space:]]*$ ]] && continue
    key="${raw%%:*}"; value="${raw#*:}"                  # split on first colon
    key="${key#"${key%%[![:space:]]*}"}"                 # lstrip key
    value="${value#"${value%%[![:space:]]*}"}"           # lstrip value
    [[ -z $key ]] && continue
    if _tum_defs_is_special "$key"; then printf 'special %s=%s\n' "$key" "$value"
    elif [[ $is_layout -eq 1 ]]; then printf 'member %s=%s\n' "$key" "$value"
    else printf 'env %s=%s\n' "$key" "$value"; fi
  done < "$file"
}

tum_defs_get() {                          # tum_defs_get <field>  (parsed rep on stdin)
  local field="$1" line
  while IFS= read -r line; do
    case "$line" in
      "special $field="*) printf '%s\n' "${line#special $field=}"; return 0 ;;
      "env $field="*)     printf '%s\n' "${line#env $field=}";     return 0 ;;
    esac
  done
  return 1
}

tum_defs_env_keys() {                     # env key names, one per line (stdin: parsed rep)
  local line k
  while IFS= read -r line; do
    [[ $line == "env "* ]] || continue
    k="${line#env }"; printf '%s\n' "${k%%=*}"
  done
}

tum_defs_inputs() {                       # input records (name<TAB>default<TAB>choices) in declaration order (stdin)
  # issue 1: an `input:` line is `input: <name> [default=<v>] [choices=<a,b>]`.
  # Emit one tab-separated record per declared input so the prompter gets the
  # default + choices, not just the name.
  local line name def ch w
  while IFS= read -r line; do
    [[ $line == "special input="* ]] || continue
    line="${line#special input=}"
    name=""; def=""; ch=""
    for w in $line; do
      if   [[ -z "$name" ]];        then name="$w"
      elif [[ "$w" == default=* ]]; then def="${w#default=}"
      elif [[ "$w" == choices=* ]]; then ch="${w#choices=}"
      fi
    done
    [[ -n "$name" ]] && printf '%s\t%s\t%s\n' "$name" "$def" "$ch"
  done
}

tum_defs_count_special() { local n=0 l; while IFS= read -r l; do [[ $l == "special "* ]] && n=$((n+1)); done; printf '%d\n' "$n"; }
tum_defs_count_env()     { local n=0 l; while IFS= read -r l; do [[ $l == "env "* ]]     && n=$((n+1)); done; printf '%d\n' "$n"; }

# tum_defs_apply_set <parsed> <sets> -> parsed rep with --set overrides applied.
# <sets> is newline-separated key=value pairs (from repeatable --set). A key that
# is a special field replaces that field's line; any other key is an env var.
# Additions (keys not in the file) are appended. Applied AFTER parsing, BEFORE
# input prompting/validation, so --set command=.. / args=.. / cwd=.. / slot=.. /
# <ENV>=.. all take effect at create time.
tum_defs_apply_set() {
  local parsed="$1" sets="$2" line key val k
  local -A override=()
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    key="${line%%=*}"; val="${line#*=}"
    override["$key"]="$val"
  done <<<"$sets"
  while IFS= read -r line; do
    k=""
    [[ "$line" == "special "* ]] && { k="${line#special }"; k="${k%%=*}"; }
    [[ "$line" == "env "* ]]     && { k="${line#env }";     k="${k%%=*}"; }
    if [[ -n "$k" ]] && [[ -n "${override[$k]+x}" ]]; then continue; fi   # replaced below
    printf '%s\n' "$line"
  done <<<"$parsed"
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    key="${line%%=*}"; val="${line#*=}"
    if _tum_defs_is_special "$key"; then printf 'special %s=%s\n' "$key" "$val"
    else printf 'env %s=%s\n' "$key" "$val"; fi
  done <<<"$sets"
}

# CLI override globals (set by cmd_borrow option parsing (the --run/--owned/--bg paths); the dispatcher
# re-injects a global -f/--profile as a per-command -f). Reset per invocation so
# repeated cmd_* calls in one shell (tests, sourcing) don't leak state.
#   _TUM_DEFFILE  : a .util/.layout path used instead of tum_defs_path
#   _TUM_TAG      : overrides the declared slot (shorthand for --set slot=..)
#   _TUM_SETS     : newline-separated key=value overrides (--set)
#   _TUM_OPT_POSITION : create-time side (right|left|top|bottom) for a utility
_tum_reset_overrides() { _TUM_DEFFILE=""; _TUM_TAG=""; _TUM_SETS=""; _TUM_OPT_POSITION="${_TUM_DEF_POSITION:-}"; _TUM_OPT_GROUP=0; _TUM_OPT_CHECK_SIZE=0; _TUM_OPT_CHECK_MIN=0; _TUM_OPT_PREVIEW=0; }
# FEAT-3/#3: clear the --session/--bg overrides the dispatcher stripped, so they
# do NOT leak into a later direct cmd_* call in the same shell (the test harness
# calls cmd_borrow etc. directly; a prior `tum close --session toggle` would
# otherwise leave _TUM_OPT_SESSION=toggle for the next cmd_borrow). tum() resets
# globals at entry, so this only matters between calls — cleared at every return.
_tum_clr_session_opts() { _TUM_OPT_SESSION="${_TUM_DEF_SESSION:-}"; _TUM_OPT_BG="${_TUM_DEF_BG:-0}"; _TUM_POOL_SESSION=""; _TUM_OPT_PANE="${_TUM_DEF_PANE:-}"; }

# ─── layout DSL helpers (Phase 5) — operate on a parsed .layout rep ───────────
# A member line is `member <name>=anchor=.., side=.., size=..`. layout_id and
# focus come through as `special layout_id=..` / `special focus=..`.
tum_layout_members() {                     # -> member names, in declaration order (stdin: parsed rep)
  local line m
  while IFS= read -r line; do
    [[ "$line" == "member "* ]] || continue
    m="${line#member }"; printf '%s\n' "${m%%=*}"
  done
}
# tum_layout_get <member> <attr> <parsed-stdin> -> attr value (anchor defaults to host)
tum_layout_get() {
  local member="$1" attr="$2" line val part k v
  while IFS= read -r line; do
    [[ "$line" == "member $member="* ]] || continue
    val="${line#member $member=}"
    while IFS= read -r part; do
      part="${part#"${part%%[![:space:]]*}"}"          # lstrip
      [[ -z "$part" ]] && continue
      k="${part%%=*}"; v="${part#*=}"
      if [[ "$k" == "$attr" ]]; then printf '%s\n' "$v"; return 0; fi
    done < <(printf '%s\n' "${val//,/$'\n'}")
    [[ "$attr" == "anchor" ]] && { printf 'host\n'; return 0; }   # anchor defaults to host
    return 1
  done
  return 1
}
tum_layout_id() {                           # tum_layout_id <file> -> layout_id (or the filename)
  local file="$1" lid
  lid="$(tum_defs_get layout_id <<<"$(tum_defs_parse "$file")")"
  [[ -z "$lid" ]] && { lid="$(basename "$file")"; lid="${lid%.*}"; }
  printf '%s\n' "$lid"
}
tum_layout_focus() {                        # tum_layout_focus <file> -> focus member (defaults to host)
  local file="$1" f
  f="$(tum_defs_get focus <<<"$(tum_defs_parse "$file")")"
  printf '%s\n' "${f:-host}"
}
tum_layout_validate() {                     # <parsed-stdin> -> 0 if every member has a side (required)
  local line member side
  while IFS= read -r line; do
    [[ "$line" == "member "* ]] || continue
    member="${line#member }"; member="${member%%=*}"
    side="$(tum_layout_get "$member" side <<<"$line")"
    [[ -n "$side" ]] || { _tum_err "tum: layout member '$member' missing required side"; return 1; }
  done
  return 0
}

# ─── state: @tum-* per-field options (0.9.0) ──────────────────────────────────
# Every managed pane carries its state as INDIVIDUAL pane-scope tmux user
# options: @tum-util, @tum-host, @tum-home, @tum-slot, @tum-geometry, @tum-src,
# @tum-layout, @tum-session, @tum-push. There is no serialized @tum-state string
# and no parsing on read: tum_state_get reads @tum-<field> directly. The pane
# title is never the source of truth (it stays free for the program/user); the
# `tum:util=..;..` form survives only as (a) a pure-string helper for display
# and (b) a format expansion inlined into list-panes scanners so the existing
# `${title#*host=}` expressions keep working against a reconstructed string, not
# the title. Pane options travel with the pane across move-pane/join-pane
# (tmux 3.0+; the project requires tmux >= 3.2).
_TUM_STATE_FIELDS=(util host home slot geometry src layout session push position exit parkhost geompct windims anchor restorepolicy)

# Derive every format from the array (F8: single source of truth). _TUM_SCAN_FMT
# (the reconstructed `tum:` string) is the PUBLIC display/test format -- kept for
# tum_state_of and for the tests that parse it; internal scanners do NOT use it.
# _TUM_SCAN_COLS is the INTERNAL tab-delimited scan format, one column per field,
# read by _tum_scan_record into _TUM_REC[] (F3/F4: bulk scanners read every field
# in one list-panes call -- no `${state#*field=}` re-parse, no per-field re-query).
_tum_scan_body='tum:'; _tum_scan_cols='#{pane_id}'
for _f in "${_TUM_STATE_FIELDS[@]}"; do
  _tum_scan_cols+=$'\t'"#{@tum-${_f}}"
    [[ "$_f" == "position" || "$_f" == "exit" || "$_f" == "parkhost" || "$_f" == "geompct" || "$_f" == "windims" || "$_f" == "anchor" || "$_f" == "restorepolicy" ]] && continue
  _tum_scan_body+="${_f}=#{@tum-${_f}};"
done
_tum_scan_body="${_tum_scan_body%;}"
_TUM_SCAN_FMT=$'#{pane_id}\t'"#{?#{@tum-util},${_tum_scan_body},}"
_TUM_STATE_OF_FMT="#{?#{@tum-util},${_tum_scan_body},}"
_TUM_SCAN_COLS="$_tum_scan_cols"
unset _f

# _tum_scan_record <line> -> fills the caller's local -A _TUM_REC[] from one
# _TUM_SCAN_COLS row. _TUM_REC[pane] is the pane id; _TUM_REC[<field>] is each
# state field. Callers declare `local -A _TUM_REC=()` first (bash dynamic scope
# routes the helper's writes into that local, so nested scans stay isolated). A
# row whose `util` field is empty is an unmanaged pane -- skip with
# [[ -n "${_TUM_REC[util]}" ]] (replaces the old tum: prefix check).
_tum_scan_record() {
  local line="$1" i=1 f
  local -a v=()
  # Split on TAB but PRESERVE empty fields. `IFS=$'\t' read -ra` collapses
  # consecutive tabs (tab is IFS-whitespace), which shifts columns when a field
  # is empty (e.g. host="" between util and home). Swap tabs for a unit
  # separator (a non-whitespace char that never appears in a validated value)
  # and split on that — empties are kept, columns stay aligned.
  line="${line//$'\t'/$'\x1f'}"
  IFS=$'\x1f' read -ra v <<<"$line"
  _TUM_REC[pane]="${v[0]:-}"
  for f in "${_TUM_STATE_FIELDS[@]}"; do _TUM_REC[$f]="${v[i++]:-}"; done
}

tum_state_managed() {                     # tum_state_managed <state-string> -> 0 if it is a tum: state
  [[ "$1" == tum:* ]]
}
tum_state_field() {                       # tum_state_field <state-string> <field> -> value (0 if present)
  local s="$1" field="$2" pair k v
  [[ "$s" == tum:* ]] || return 1
  IFS=';' read -ra pair <<<"${s#tum:}"
  for pair in "${pair[@]}"; do
    k="${pair%%=*}"; v="${pair#*=}"
    [[ "$k" == "$field" ]] && { printf '%s\n' "$v"; return 0; }
  done
  return 1
}
tum_state_of() {                          # tum_state_of <pane> -> reconstructed tum: string (empty if unmanaged)
  _tm display-message -p -t "$1" "$_TUM_STATE_OF_FMT" 2>/dev/null
}
tum_state_has_prefix() {                  # tum_state_has_prefix <pane> -> 0 if managed (@tum-util set)
  local u; u="$(_tm show-options -p -v -t "$1" @tum-util 2>/dev/null)"
  [[ -n "$u" ]]
}
tum_state_get() {                         # tum_state_get <pane> <field> -> value (F9: exit 1 unset, exit 2 dead pane)
  # Unset on a LIVE pane returns exit 1 + empty (the historical contract tests
  # expect); a DEAD pane or broken socket returns exit 2 so callers that need to
  # distinguish "no state" from "transport failure" can. The pane-liveness probe
  # is one display-message call; the value read stays show-options (proven path).
  local pane="$1" field="$2" v
  _tm display-message -p -t "$pane" '#{pane_id}' >/dev/null 2>&1 || return 2
  v="$(_tm show-options -p -v -t "$pane" "@tum-$field" 2>/dev/null)" || return 1
  printf '%s\n' "$v"
}
tum_state_set() {                         # tum_state_set <pane> <field> <value> (direct @tum-<field> write)
  _tm set-option -p -t "$1" "@tum-$2" "$3" 2>/dev/null || true
}
tum_state_wipe() {                        # tum_state_wipe <pane> — unset every @tum-* option
  local f
  for f in "${_TUM_STATE_FIELDS[@]}"; do
    _tm set-option -pu -t "$1" "@tum-$f" 2>/dev/null || true
  done
}

# _tum_stamp <pane> <opt> <val> — one @tum-* pane stamp. Under --dry-run the
# set-option is NOT 2>/dev/null'd (the trace IS the point); in a real run the
# redirect + `|| true` suppress the ~11 "no such pane" floods if a fast-exiting
# command closes the pane between the race guard and here (belt-and-suspenders).
_tum_stamp() {
  if (( ${_TUM_OPT_DRY_RUN:-0} )); then _tm set-option -p -t "$1" "$2" "$3"
  else _tm set-option -p -t "$1" "$2" "$3" 2>/dev/null || true; fi
}
tum_target() {                            # tum_target [prompt] -> echo the target pane id (exit 1 if none). F5: stdout, no global.
  local prompt="${1:-flip: pick a pane}"   # PICK-1: each caller passes its own verb
  local focused host id line hostv
  local -A _TUM_REC=()
  focused="$(tum_current_pane)"
  if tum_state_has_prefix "$focused"; then printf '%s\n' "$focused"; return 0; fi
  host="$focused"
  local -a shown=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"
    [[ "$hostv" == "$host" ]] && shown+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#shown[@]}" in
    0) return 1 ;;
    1) printf '%s\n' "${shown[0]}"; return 0 ;;
    *) printf '%s\n' "$(_tum_pick "$prompt" "${shown[@]}")"; return 0 ;;
  esac
}

# _tum_pane_override -> echo the --pane <id> when set, validated. C2 single read
# point: every --pane-aware handler calls this first instead of parsing --pane.
#   rc 0 + pane id on stdout: --pane was given and the pane exists & is managed.
#   rc 1: --pane was not given (caller falls back to its normal resolution).
#   rc 2 + stderr message: --pane was given but malformed / dead / unmanaged.
_tum_pane_override() {
  local p="${_TUM_OPT_PANE:-}"
  [[ -n "$p" ]] || return 1
  [[ "$p" =~ ^%[0-9]+$ ]] || { _tum_err "tum: --pane needs a pane index (0,1,2…) or --pane-id a pane id like %5 (got '$p')"; return 2; }
  _tm display-message -p -t "$p" '#{pane_id}' >/dev/null 2>&1 \
    || { _tum_err "tum: --pane $p does not exist"; return 2; }
  tum_state_has_prefix "$p" || { _tum_err "tum: --pane $p is not a tum-managed pane"; return 2; }
  printf '%s\n' "$p"
}

# _tum_pane_resolve_index <index> -> pane id (%N) of the pane at <index> in the
# current window (the focused/target pane's window), via `tmux list-panes`.
# list-panes prints one line per pane with #{pane_index} #{pane_id}; we match the
# index exactly (not positional). rc 0 + id on stdout; rc 2 + stderr if out of
# range. Used by the dispatcher to turn `--pane <index>` into the resolved id in
# _TUM_OPT_PANE (so every --pane-aware handler reads one variable, as before).
_tum_pane_resolve_index() {
  local idx="$1" win id
  win="$(_tm display-message -p -t "$(tum_current_pane)" '#{window_id}' 2>/dev/null)" || true
  if [[ -n "$win" ]]; then
    id="$(_tm list-panes -t "$win" -F '#{pane_index} #{pane_id}' 2>/dev/null | awk -v n="$idx" '$1==n{print $2; exit}')"
  else
    id="$(_tm list-panes -F '#{pane_index} #{pane_id}' 2>/dev/null | awk -v n="$idx" '$1==n{print $2; exit}')"
  fi
  [[ -n "$id" ]] || { _tum_err "tum: --pane index $idx is out of range (no pane at index $idx in this window)"; return 2; }
  printf '%s\n' "$id"
}

# ─── _tm: tmux wrapper (honors TUM_SOCKET / TUM_TMUX / TUM_DEBUG / --dry-run) ──
# --dry-run (the global _TUM_OPT_DRY_RUN) prints every tmux command to stderr
# and skips execution of MUTATING commands (set-option, kill-pane, move-pane,
# split-window, ...). READ commands (show-options, list-panes, display-message,
# has-session, ...) still execute so command logic can decide what to mutate.
_tm() {
  local bin="${TUM_TMUX:-tmux}" sock="${TUM_SOCKET:-}" sub="${1:-}"
  [[ -n "${TUM_DEBUG:-}" ]] && printf 'tum+ tmux %s\n' "${*:-}" >&2
  if (( ${_TUM_OPT_DRY_RUN:-0} )); then
    printf 'tum# (dry-run) tmux %s\n' "${*:-}" >&2
    case "$sub" in
      show-options|show-hooks|show-buffer|show-environment|show-messages|\
      list-panes|list-sessions|list-windows|list-keys|list-buffers|list-clients|list-environment|\
      display-message|display-popup|has-session|info|capture-pane|server-info)
        ;;   # read: fall through and execute
      *) return 0 ;;   # write: skip
    esac
  fi
  if [[ -n "$sock" ]]; then "$bin" -L "$sock" -f /dev/null "$@"; else "$bin" "$@"; fi
}
_tm_split() { local t="$1" s="${2:-h}"; _tm split-window "-$s" -F '#{pane_id}' -P -d -t "$t"; }   # -> new pane id (%N)
_tm_join()  { _tm join-pane -s "$1" -t "$2" -d; }                                  # join src into dst
_tm_list()  { local fmt="${1:-#{pane_id}}"; _tm list-panes -a -F "$fmt"; }
_tm_popup() { _tm display-popup "$@"; }                                            # tmux >= 3.2

# ─── borrow spine (Phase 2) ───────────────────────────────────────────────────
tum_defs_dir() {                          # -> the definitions directory (XDG aware)
  local xdg="${XDG_CONFIG_HOME:-$HOME/.config}"
  printf '%s/tum\n' "$xdg"
}
_tum_datadir() {                          # -> the data dir (FEAT-3): TUM_DATA_DIR / installed share/tum / source root
  if [[ -n "${TUM_DATA_DIR:-}" ]]; then printf '%s\n' "$TUM_DATA_DIR"
  elif [[ -d "$_TUM_ROOT/share/tum" ]]; then printf '%s/share/tum\n' "$_TUM_ROOT"
  else printf '%s\n' "$_TUM_ROOT"; fi
}
tum_defs_path() {                         # tum_defs_path <name> -> .util/.layout path (or exit 1)
  # FEAT-3: search the config dir first, then the data dir (layouts/ + utils/,
  # installed by `make install`), then the source-tree examples/ fallback (so
  # `tum borrow dev` works out of the checkout, before install).
  local name="$1" d f dd
  d="$(tum_defs_dir)"
  for f in "$d/$name.util" "$d/$name.layout"; do
    [[ -f "$f" ]] && { printf '%s\n' "$f"; return 0; }
  done
  dd="$(_tum_datadir)"
  for f in "$dd/layouts/$name.layout" "$dd/utils/$name.util"; do
    [[ -f "$f" ]] && { printf '%s\n' "$f"; return 0; }
  done
  for f in "$_TUM_ROOT/examples/$name.layout" "$_TUM_ROOT/examples/$name.util"; do
    [[ -f "$f" ]] && { printf '%s\n' "$f"; return 0; }
  done
  return 1
}
_tum_member_def() {                        # _tum_member_def <name> -> a layout member's .util path
  # Resolve from the user's definitions dir first; when a layout was loaded BY
  # PATH (_TUM_DEFFILE), also look in the layout file's own directory so a
  # self-contained layout (e.g. examples/multi-utility.layout + its member
  # .util files) works without installing anything into ~/.config/tum/.
  local m="$1" f d
  f="$(tum_defs_path "$m" 2>/dev/null)" && { printf '%s\n' "$f"; return 0; }
  if [[ -n "${_TUM_DEFFILE:-}" ]]; then
    d="$(cd "$(dirname "$_TUM_DEFFILE")" 2>/dev/null && pwd)"
    [[ -n "$d" && -f "$d/$m.util" ]] && { printf '%s\n' "$d/$m.util"; return 0; }
  fi
  return 1
}
tum_defs_list() {                         # -> all utility/layout names (one per line)
  local d f n
  d="$(tum_defs_dir)"
  [[ -d "$d" ]] || return 0
  for f in "$d"/*.util "$d"/*.layout; do
    [[ -f "$f" ]] || continue
    n="${f##*/}"; n="${n%.*}"
    printf '%s\n' "$n"
  done
}
_tum_pick_def() {                         # _tum_pick_def -> a chosen name (via picker)
  local items out defdir preview
  items="$(mktemp)"; out="$(mktemp)"
  tum_defs_list > "$items"
  defdir="$(tum_defs_dir)"
  preview="cat $defdir/{1}.util 2>/dev/null || cat $defdir/{1}.layout 2>/dev/null || true"
  tum_picker "borrow: pick a utility or layout" "$items" "$out" "$preview"
  [[ -s "$out" ]] && cat "$out"
  rm -f "$items" "$out"
}
# _tum_util_tags <util> -> the comma-joined `tags:` labels from the utility's
# .util definition (empty if the util has no def or declares no tags). Used by
# `tum ls` for the Tags column and the --tag filter (#30).
_tum_util_tags() {
  local util="$1" def
  def="$(tum_defs_path "$util" 2>/dev/null)" || return 0
  [[ -f "$def" ]] || return 0
  tum_defs_get tags <<<"$(tum_defs_parse "$def")"
}
# _tum_tags_has <tags> <label> -> 0 if <label> is one of the comma-separated
# tags (whitespace-trimmed), 1 otherwise. Empty tags -> 1. Used by the #30 filter.
_tum_tags_has() {
  local tags="$1" label="$2" t _ifs=$IFS
  [[ -n "$tags" ]] || return 1
  IFS=',' read -ra _a <<<"$tags"
  IFS=$_ifs
  for t in "${_a[@]}"; do
    t="${t#"${t%%[![:space:]]*}"}"; t="${t%"${t##*[![:space:]]}"}"
    [[ "$t" == "$label" ]] && return 0
  done
  return 1
}
# _tum_def_label <file> -> the picker display label for a .util/.layout: the
# basename, plus "(min N)" when the def declares `min-size:` (#29), plus
# "[too small]" when a size check is active and the current host pane is smaller
# than that minimum. Layouts get the bare basename (no single minimum).
_tum_def_label() {
  local f="$1" base mn hh check=0
  base="${f##*/}"
  [[ "$f" == *.util ]] || { printf '%s\n' "$base"; return; }
  mn="$(tum_defs_get min-size <<<"$(tum_defs_parse "$f")" 2>/dev/null)"
  [[ -n "$mn" ]] || { printf '%s\n' "$base"; return; }
  base="$base (min $mn)"
  (( ${_TUM_OPT_CHECK_SIZE:-0} )) && check=1
  (( ${_TUM_OPT_CHECK_MIN:-0} )) && check=1
  [[ $check -eq 0 ]] && case "$(_tm show-options -g -v @tum-check-small 2>/dev/null || true)" in on|1) check=1 ;; esac
  if [[ $check -eq 1 ]]; then
    hh="$(_tm display-message -p -t "$(tum_current_pane)" '#{pane_height}' 2>/dev/null || echo 0)"
    [[ "$hh" =~ ^[0-9]+$ ]] && (( hh < mn )) && base="$base [too small]"
  fi
  printf '%s\n' "$base"
}
tum_current_pane() {                      # the host pane (focused; TUM_TARGET_PANE override for tests)
  if [[ -n "${TUM_TARGET_PANE:-}" ]]; then printf '%s\n' "$TUM_TARGET_PANE"
  else _tm display-message -p '#{pane_id}'; fi
}

tum_validate() {                          # tum_validate <command> <parsed> -> 0 if ok
  local cmd="$1" parsed="$2" key
  if [[ "$cmd" == */* ]]; then
    [[ -x "$cmd" ]] || { _tum_err "tum: command not executable: $cmd"; return 1; }
  else
    command -v "$cmd" >/dev/null 2>&1 || { _tum_err "tum: command not found: $cmd"; return 1; }
  fi
  while IFS= read -r key; do              # env keys must be valid variable names (R2)
    [[ -n "$key" ]] || continue
    if ! [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
      _tum_err "tum: invalid env key (not a variable name): $key"; return 1
    fi
  done < <(tum_defs_env_keys <<<"$parsed")
  return 0
}

tum_slot_for() {                          # tum_slot_for <host-pane> [declared-slot] -> a free slot
  # A slot is a one-character handle (0-9, a-z) so `tum flip 3` is short. It
  # must be UNIQUE ACROSS THE WHOLE SERVER, not just one window: a hidden pane
  # parked in another session still owns its slot, and a new pane must not
  # reuse it. So we scan every managed pane everywhere (list-panes -a) and test
  # EXACT membership with an associative array.
  # The old code built one delimiter-free text string of taken slots and tested
  # a substring glob (`[[ "$taken" != *"$c"* ]]`): plain text search cannot
  # separate `1` from `13` or `10` (the character `1` lives inside all three),
  # and it scanned only the host's window — so hidden panes elsewhere silently
  # reused the same slot. Exact membership + global scan fixes both.
  local host="$1" declared="${2:-}" line id slotv c
  local -A taken=()
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    slotv="${_TUM_REC[slot]}"
    [[ -n "$slotv" ]] && taken["$slotv"]=1
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  # honor an explicit declared slot only if it is genuinely free (exact test)
  if [[ -n "$declared" ]] && [[ -z "${taken[$declared]+x}" ]]; then
    printf '%s\n' "$declared"; return 0
  fi
  for c in 1 2 3 4 5 6 7 8 9 0 a b c d e f g h i j k l m n o p q r s t u v w x y z; do
    [[ -z "${taken[$c]+x}" ]] && { printf '%s\n' "$c"; return 0; }
  done
  # 36-cap fallback: all single-char slots taken (rare — 36+ live managed
  # panes). Reuse `z` and warn, so the new pane is still addressable by name.
  # A pane-id-stamped fallback is a future refinement; it would need the
  # create-then-stamp flow at every caller (6 sites).
  printf 'tum: all 36 slots taken; reusing z — address this pane by name\n' >&2
  printf '%s\n' "z"
}

# _tum_slot_is_taken <slot> [except-pane] -> rc 0 if another pane owns <slot>
# globally, rc 1 if free. A3: the single uniqueness check shared by --tag (at
# create) and cmd_tag (at retag), so the "no two tags are the same" rule is
# enforced from one place. [except-pane] lets cmd_tag exclude the pane being
# retagged (it still owns its old slot until the rename lands).
_tum_slot_is_taken() {
  local query="$1" except="${2:-}" line id slotv
  local -A _TUM_REC=()
  [[ -n "$query" ]] || return 1
  while IFS=$'\t' read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    [[ "$id" == "$except" ]] && continue
    slotv="${_TUM_REC[slot]}"
    [[ "$slotv" == "$query" ]] && return 0
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  return 1
}


tum_hidden_session() {
  # Honor the @tum-hidden-session config option (issue: "hidden-session is no
  # use — the runtime derives it internally"). Precedence: config option, then
  # the TUM_HIDDEN_SESSION env var, then the historical default "tum-hidden".
  local v
  v="$(_tm show-options -v -g @tum-hidden-session 2>/dev/null)" || true
  if [[ -n "$v" ]]; then printf '%s\n' "$v"; else printf '%s\n' "${TUM_HIDDEN_SESSION:-tum-hidden}"; fi
}
tum_ensure_hidden() {                       # create/size the default stash (delegates to tum_ensure_session)
  tum_ensure_session "$(tum_hidden_session)"
}

# ─── stash model (0.9.0) ────────────────────────────────────────────────
# Each hidden utility is parked in its stash session, recorded in the
# pane's @tum-session option. The default lot is tum-hidden (the historical
# name, kept via TUM_HIDDEN_SESSION); toggle lots (tum-toggle-<host>) and
# user-named lots (tum-<user>) arrive with the toggle/--session steps. Every
# tum-managed session carries @tum-managed 1 so tum can discover its own
# stashes. An empty lot is killed (Q-P4.10).
tum_ensure_session() {                      # tum_ensure_session <name> -> create at 200x100 if absent, tag @tum-managed
  local name="$1"
  [[ -n "$name" ]] || return 1
  if ! _tm has-session -t "$name" 2>/dev/null; then
    _tm new-session -d -s "$name" -x 200 -y 100 2>/dev/null || return 1
  fi
  _tm set-option -t "$name" @tum-managed 1 2>/dev/null || true
  _tm set-option -t "$name" window-size manual 2>/dev/null || true
  _tm resize-window -t "$name" -x 200 -y 100 2>/dev/null || true
}
tum_kill_if_empty() {                       # tum_kill_if_empty <name> -> kill a @tum-managed session with no MANAGED panes
  local name="$1" cnt managed
  [[ -n "$name" ]] || return 1
  managed="$(_tm show-options -v -t "$name" @tum-managed 2>/dev/null)"
  [[ "$managed" == "1" ]] || return 0       # only reap tum-managed sessions
  # count panes that carry @tum-util (managed); a fresh session's initial shell
  # pane is unmanaged and does not keep the lot alive.
  cnt="$(_tm list-panes -t "$name" -F '#{@tum-util}' 2>/dev/null | grep -c .)"
  [[ "${cnt:-0}" -eq 0 ]] && _tm kill-session -t "$name" 2>/dev/null || true
}
# tum_park <pane> -> move pane into its @tum-session stash (hide).
# Captures geometry first, ensures the lot exists, moves the pane there, clears
# @tum-host (hidden = no host). @tum-session is stamped to the lot name if it
# was empty (so the stash is always recorded).
tum_park() {
  local pane="$1" lot
  lot="$(tum_state_get "$pane" session 2>/dev/null)"
  [[ -n "$lot" ]] || { lot="$(tum_hidden_session)"; tum_state_set "$pane" session "$lot"; }
  tum_geom_capture "$pane"
  tum_ensure_session "$lot" \
    || { _tum_err "tum: could not ensure stash session '$lot'"; return 1; }
  _tm_move "$pane" "$lot:" \
    || { _tum_err "tum: could not park pane $pane (move-pane failed; lot '$lot' may be too small)"; return 1; }
  # record which host parked this utility, so `tum status` shows the host glyph
  # only on that pane (issue A1: pool hidden utilities must not make every pane
  # look like a host). Cleared on unpark.
  tum_state_set "$pane" parkhost "$(tum_state_get "$pane" host 2>/dev/null)"
  tum_state_set "$pane" host ""
}
# tum_unpark <pane> <host> -> move pane back to the host window (show), restore
# geometry, set @tum-host. Kills the stash if it is now empty.
tum_unpark() {
  local pane="$1" host="$2" lot side flags policy size anchor warned=0
  # sticky position (Step 24): rejoin on the side last set by `tum position`.
  # Default right (-h), falling back to -v if the host is too narrow.
  side="$(tum_state_get "$pane" position 2>/dev/null)"
  [[ -n "$side" ]] || side=right
  # geometry rework: size rides the join itself (join-pane -l), chosen by the
  # restore/follow policy — no 50/50 join followed by a stealing resize. The
  # anchor recorded at capture is preferred as the join TARGET (the pane comes
  # back beside the pane it actually used to split), the host when the anchor
  # is gone, and the HOST when the anchor has become too small to split
  # (below the floor — joining beside a 1-column pane would crush it).
  policy="$(_tum_geom_show_policy "$pane" "$host")"
  # --strict (U3's force-the-layout): restore the recorded geometry even when
  # the window has changed — the explicit override of the follow default.
  (( ${_TUM_OPT_STRICT:-0} )) && policy=restore
  anchor="$(tum_state_get "$pane" anchor 2>/dev/null)" || true
  local tgt="$host" floor="$(_tum_geom_floor)" _aw _fw
  _fw="${floor%x*}"
  if [[ -n "$anchor" ]] && _tm display-message -p -t "$anchor" '#{pane_id}' >/dev/null 2>&1 \
     && [[ "$(_tm display-message -p -t "$anchor" '#{window_id}' 2>/dev/null)" \
          == "$(_tm display-message -p -t "$host" '#{window_id}' 2>/dev/null)" ]]; then
    _aw="$(_tm display-message -p -t "$anchor" '#{pane_width}' 2>/dev/null)" || true
    if [[ "$_aw" =~ ^[0-9]+$ ]] && (( _aw / 2 >= _fw )); then tgt="$anchor"; fi
  fi
  size="$(_tum_geom_join_size "$pane" "$host" "$policy")"
  # U2/U3: the restore clamp must ALSO respect the join target's region — a
  # recorded 49-col pane rejoining a 43-col anchor must take at most
  # (anchor - floor), never squeeze the anchor below the floor. When the
  # recorded size cannot fit the region at all, follow instead (plain join).
  if [[ -n "$size" ]]; then
    local _tw _th
    _tw="$(_tm display-message -p -t "$tgt" '#{pane_width}' 2>/dev/null)" || true
    _th="$(_tm display-message -p -t "$tgt" '#{pane_height}' 2>/dev/null)" || true
    if [[ "$side" == right || "$side" == left ]] && [[ "$_tw" =~ ^[0-9]+$ ]]; then
      local _max=$(( _tw - _fw ))
      (( _max < 1 )) && size=""
      if [[ -n "$size" && "$size" =~ ^([0-9]+)x([0-9]+)$ ]]; then
        local _w="${BASH_REMATCH[1]:-0}"; (( _w > _max )) && { size=""; }
      fi
    elif [[ "$side" == top || "$side" == bottom ]] && [[ "$_th" =~ ^[0-9]+$ ]]; then
      local _fh2 _maxh
      _fh2="${floor#*x}"; _maxh=$(( _th - _fh2 ))
      (( _maxh < 1 )) && size=""
      if [[ -n "$size" && "$size" =~ ^([0-9]+)x([0-9]+)$ ]]; then
        local _h="${BASH_REMATCH[2]:-0}"; (( _h > _maxh )) && { size=""; }
      fi
    fi
  fi
  if ! _tum_join_sized "$pane" "$tgt" "$side" "$size"; then
    # fall back: plain joins (narrow host / recorded size unusable)
    # shellcheck disable=SC2086
    _tm join-pane $(_tum_side_flags "$side" 2>/dev/null || echo -h) -s "$pane" -t "$host" -d 2>/dev/null \
      || _tm join-pane -h -s "$pane" -t "$host" -d 2>/dev/null \
      || _tm join-pane -v -s "$pane" -t "$host" -d 2>/dev/null \
      || { _tum_err "tum: could not unpark pane $pane beside $host (join-pane failed)"; return 1; }
  fi
  tum_state_set "$pane" host "$host"
  tum_state_set "$pane" parkhost ""
  # clamp notice (U2): a restore that had to be clipped says so once, quietly
  if [[ "$policy" == restore && -n "$size" ]]; then
    local g W live Wc
    g="$(tum_state_get "$pane" geometry 2>/dev/null)" || true
    if [[ "$g" =~ ^([0-9]+)x([0-9]+)$ ]]; then
      W="${BASH_REMATCH[1]}"
      live="$(_tm display-message -p -t "$pane" '#{pane_width}x#{pane_height}' 2>/dev/null)" || true
      if [[ -n "$live" && "$live" != "$g" ]] && (( W > 0 )); then
        if _tum_verbose_p; then printf 'tum: restored %s at %s (recorded %s; window changed)\n' "$pane" "$live" "$g" >&2; fi
      fi
    fi
  fi
  lot="$(tum_state_get "$pane" session 2>/dev/null)"
  [[ -n "$lot" ]] && tum_kill_if_empty "$lot"
  return 0
}

# _tum_geom_show_policy <pane> [host] -> "restore"|"follow" honoring the
# override chain: per-pane @tum-restore-policy > global @tum-restore-policy >
# auto (the unchanged-window rule, which needs the HOST to probe its window).
# Values: restore | follow | auto (default auto).
_tum_geom_show_policy() {
  local pane="$1" v
  v="$(tum_state_get "$pane" restorepolicy 2>/dev/null)" || true
  [[ -z "$v" ]] && { v="$(_tm show-options -g -v @tum-restore-policy 2>/dev/null || true)"; }
  case "$v" in
    restore|follow) printf '%s' "$v" ;;
    *) _tum_geom_policy "$pane" "${2:-}" ;;
  esac
}

# tum_chooser <prompt> <items_file> <output_file> — the chooser contract.
# If @tum-chooser is explicitly set, that script MUST be found (else an error —
# no silent fallback); its convention is `$script prompt items out`. If
# @tum-chooser is NOT set, this falls back to the internal numbered-list picker
# (reads the choice from stdin). Exit 0 + non-empty output file = a selection;
# non-zero / empty = cancelled or error.
tum_chooser() {
  local prompt="$1" items="$2" out="$3" script
  script="$(_tm show-options -v -g @tum-chooser 2>/dev/null || _tm show-options -v -s @tum-chooser 2>/dev/null || true)"
  if [[ -n "$script" ]]; then
    if ! command -v "$script" >/dev/null 2>&1; then
      echo "tum: \@tum-chooser set to '$script' but not found on PATH" >&2
      return 1
    fi
    "$script" "$prompt" "$items" "$out" 2>/dev/null
    return $?
  fi
  : > "$out"
  local n=0 line choice
  local -a lines=()
  while IFS= read -r line; do n=$((n+1)); lines+=("$line"); printf '%d) %s\n' "$n" "$line" >&2; done < "$items"
  [[ $n -eq 0 ]] && return 1
  printf '%s: ' "$prompt" >&2
  read -r choice || return 1
  if [[ "$choice" =~ ^[0-9]+$ ]] && [[ "$choice" -ge 1 ]] && [[ "$choice" -le $n ]]; then
    local _chosen="${lines[$((choice-1))]}"
    printf '%s\n' "${_chosen%%$'\t'*}" > "$out"; return 0    # field 1 (the key) — matches tpick (issue 11)
  fi
  return 1
}

_tum_pane_preview() {                      # -> a preview template that captures pane {1}'s screen, CLIPPED to the preview pane
  local tm="${TUM_TMUX:-tmux}" sock="${TUM_SOCKET:-}" clip
  # PICK-3: the clip is sized by fzf's FZF_PREVIEW_LINES / FZF_PREVIEW_COLUMNS
  # (set at preview time), NOT the popup size; tum-clip-preview is ANSI-aware
  # (SGR colour codes carry no visible width and survive the cut, so a coloured
  # line is cut on a visible-column boundary). capture -e keeps colour; -J joins
  # wrapped lines. Defaults inside the clipper cover a non-fzf caller.
  clip="$_TUM_ROOT/scripts/tum-clip-preview"
  [[ -x "$clip" ]] || clip="${TUM_DATA_DIR:-}/tum-clip-preview"
  if [[ -n "$sock" ]]; then printf '%s -L %s capture-pane -p -J -e -t {1} 2>/dev/null | "%s"' "$tm" "$sock" "$clip"
  else printf '%s capture-pane -p -J -e -t {1} 2>/dev/null | "%s"' "$tm" "$clip"; fi
}

# tum_picker <prompt> <items_file> <output_file> [preview_tmpl] [--multi]
#   items: one per line, "key<TAB>display" or bare "key" (tpick normalizes).
#   A live preview (and --multi) is used when tpick is available; the
#   selected key(s) are written to output_file, one per line. tpick returns
#   the whole "key<TAB>display[<TAB>...]" line; tum_picker extracts the key
#   (first field) itself so the picker stays field-agnostic. Precedence: an
#   explicit @tum-chooser override wins (no preview — preserves a user's
#   installed chooser); else tpick (TPICK env / @tum-picker / PATH);
#   else the tum_chooser numbered-list fallback.
#
#   @tum-popup (env TUM_POPUP), when on, passes --popup to tpick so the
#   chooser floats in a tmux popup. Only honored on the tpick path and
#   only when NOT already inside a display-popup (TUM_IN_POPUP=1, set by the
#   keymap's display-popup bindings): tmux cannot nest popups.
_tum_use_popup() {                          # -> 0 if the picker should float a popup, 1 if inline
  # Popup is always on (tum is tmux-only, $TMUX is always set). It is forced
  # inline by --no-popup, TUM_NO_POPUP=1, or the TUM_IN_POPUP nested guard.
  [[ -n "${TUM_IN_POPUP:-}" ]] && return 1
  (( ${_TUM_OPT_NO_POPUP:-0} )) && return 1
  [[ -n "${TUM_NO_POPUP:-}" ]] && return 1
  return 0
}
# _tum_use_color -> 0 if output should be colored, 1 otherwise. Honors the
# global _TUM_OPT_COLOR (always|auto|never, default auto) and @tum-color config.
_tum_use_color() { _tum_color_mode_on "${_TUM_OPT_COLOR:-auto}"; }
# _tum_color <code> <text> -> ANSI-colored text, or plain text when color is off.
_TUM_COL_RESET=$'\033[0m'
_tum_color() { local code="$1" text="$2"; if _tum_use_color; then printf '%s%s%s' "$code" "$text" "$_TUM_COL_RESET"; else printf '%s' "$text"; fi; }

_tum_result() {                           # _tum_result <pane|id> — emit a result id (D1: silent interactive)
  # `tum borrow` etc. return the new pane id on stdout. In an interactive
  # terminal that is noise (you can see the pane appear), so stay silent unless
  # -v/--verbose. When stdout is a pipe (a script, $(), tests) the id is still
  # printed so `p=$(tum borrow ...)` keeps working. --json prints structured.
  local pane="$1"
  if   (( ${_TUM_OPT_JSON:-0} ));    then printf '{"pane":"%s"}\n' "$pane"
  elif (( ${_TUM_OPT_VERBOSE:-0} )) || ! [[ -t 1 ]]; then printf '%s\n' "$pane"
  fi
}

# _tum_core_emit <pane...> — tty-aware pane-id output for the core commands
# (move/create/query/hide). Honors --print-pane-id (force on), --quiet (off),
# and --json (a JSON array of {"pane":...}). Default: print one id per line
# only when stdout is not a tty (piped/scripted) or -v is on — silent in an
# interactive terminal, so the id is available to scripts without disturbing
# the terminal. Mirrors _tum_result's D1 policy, extended for the core
# commands' --print-pane-id / --quiet flags.
_tum_core_emit() {
  (( ${_TUM_OPT_QUIET:-0} )) && return 0
  local p first=1
  if (( ${_TUM_OPT_JSON:-0} )); then
    printf '['; for p in "$@"; do (( first )) || printf ','; printf '{"pane":"%s"}' "$p"; first=0; done; printf ']\n'
  elif (( ${_TUM_OPT_VERBOSE:-0} )) || (( ${_TUM_OPT_PRINT_PANE:-0} )) || ! [[ -t 1 ]]; then
    printf '%s\n' "$@"
  fi
}

# _tum_apply_size <pane> <size> — best-effort resize for the core commands'
# --size. <size> is WxH (cells), W%xH% (percent), or N (cells width). Used by
# move (after a show) and create (after a split) to set geometry at placement.
_tum_apply_size() {
  local pane="$1" size="$2"
  if [[ "$size" =~ ^([0-9]+)%x([0-9]+)%$ ]]; then
    _tm resize-pane -t "$pane" -x "${BASH_REMATCH[1]}%" -y "${BASH_REMATCH[2]}%" 2>/dev/null || true
  elif [[ "$size" =~ ^([0-9]+)x([0-9]+)$ ]]; then
    _tm resize-pane -t "$pane" -x "${BASH_REMATCH[1]}" -y "${BASH_REMATCH[2]}" 2>/dev/null || true
  elif [[ "$size" =~ ^[0-9]+$ ]]; then
    _tm resize-pane -t "$pane" -x "$size" 2>/dev/null || true
  else
    _tum_err "tum: bad size '$size' (want WxH, W%xH%, or N)"; return 1
  fi
}
_tum_c_green=$'\033[32m'; _tum_c_yellow=$'\033[33m'; _tum_c_red=$'\033[31m'; _tum_c_cyan=$'\033[36m'; _tum_c_bold=$'\033[1m'
_tum_pick() {                              # _tum_pick <prompt> <pane...> -> chosen pane id (PICK-2: items = full tum ls row)
  local prompt="$1"; shift
  local items out raw p preview id line allhost
  local -A want=() _TUM_REC=()
  for p in "$@"; do want[$p]=1; done
  items="$(mktemp)"; out="$(mktemp)"; raw="$(mktemp)"
  allhost="$(_tm list-panes -a -F '#{pane_id}' 2>/dev/null)"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${want[$id]:-}" ]] || continue
    printf '%s\t%s\n' "$id" "$(_tum_ls_row_from_rec "$allhost")" >> "$raw"
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  _tum_picker_rows < "$raw" > "$items"
  preview="$(_tum_pane_preview)"
  tum_picker "$prompt" "$items" "$out" "$preview"
  [[ -s "$out" ]] && cat "$out"
  rm -f "$items" "$out" "$raw"
}
_tum_pick_multi() {                        # _tum_pick_multi <prompt> <pane...> -> chosen pane id(s) (multi, PICK-2: ls rows)
  local prompt="$1"; shift
  local items out raw p preview id line allhost
  local -A want=() _TUM_REC=()
  for p in "$@"; do want[$p]=1; done
  items="$(mktemp)"; out="$(mktemp)"; raw="$(mktemp)"
  allhost="$(_tm list-panes -a -F '#{pane_id}' 2>/dev/null)"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${want[$id]:-}" ]] || continue
    printf '%s\t%s\n' "$id" "$(_tum_ls_row_from_rec "$allhost")" >> "$raw"
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  _tum_picker_rows < "$raw" > "$items"
  preview="$(_tum_pane_preview)"
  tum_picker "$prompt" "$items" "$out" "$preview" --multi
  [[ -s "$out" ]] && cat "$out"
  rm -f "$items" "$out" "$raw"
}

# tum_prompt_inputs <parsed> -> collects answers for every declared input (in
# declaration order) into the global _TUM_INPUTS (name=value, one per line).
# tprompt >= 0.8.4 contract: answers come from the terminal when interactive,
# or from --answers-from <file> when scripted (piped stdin is deprecated for
# answers). An input with no default= is marked required (!name) so tprompt
# itself fails naming the input when the answer is empty/missing. Called only
# at create time.
tum_prompt_inputs() {
  # issue 2: shell out to tprompt (hard dep). Each declared input becomes a
  # positional spec `(!)name|prompt|default|values`; a field without default=
  # gets the required marker (!) in tprompt's inline grammar. Output is
  # `name=value` lines -> _TUM_INPUTS.
  local parsed="$1" name def ch
  local -a specs=()
  while IFS=$'\t' read -r name def ch; do
    [[ -n "$name" ]] || continue
    [[ -n "${def:-}" ]] || name="!$name"          # no default -> required
    specs+=("$name|$name|${def:-}|${ch:-}")
  done < <(tum_defs_inputs <<<"$parsed")
  _TUM_INPUTS=""
  (( ${#specs[@]} == 0 )) && return 0
  if ! command -v tprompt >/dev/null 2>&1; then
    echo "tum: input declarations require tprompt (not found on PATH); install tprompt or remove the input: lines" >&2
    return 1
  fi
  local out rc err="" ansf=""
  if [[ -t 0 ]]; then
    # interactive: prompts render on the terminal, stdout stays parseable
    out="$(tprompt --no-tmux --error-message -- "${specs[@]}" 2>/tmp/tum-tp.err)"; rc=$?
  else
    # scripted: tee our stdin into a temp answers file — one line per input,
    # declaration order — and hand tprompt --answers-from.
    ansf="$(mktemp /tmp/tum-answers.XXXXXX)"
    cat > "$ansf"
    out="$(tprompt --no-tmux --error-message --answers-from "$ansf" -- "${specs[@]}" 2>/tmp/tum-tp.err)"; rc=$?
    rm -f "$ansf"
  fi
  err="$(cat /tmp/tum-tp.err 2>/dev/null)"; rm -f /tmp/tum-tp.err
  if [[ $rc -ne 0 ]]; then
    # tprompt ran with --error-message, so every failure path (required field,
    # answers-from shortfall, cancel, timeout) has already named the reason on
    # stderr — relay it verbatim. The synthesis below is only a last resort
    # for the impossible case of tprompt failing while saying nothing.
    if [[ -z "$err" ]]; then
      local -a missing=()
      while IFS=$'\t' read -r name def ch; do
        [[ -n "$name" && -z "${def:-}" ]] && missing+=("$name")
      done < <(tum_defs_inputs <<<"$parsed")
      (( ${#missing[@]} )) && err="tum: missing input: ${missing[*]}"
    fi
    # An unanswered input is an interactive-request failure, not a silent-mode
    # message: ALWAYS on stderr (never gated on -v / routed to a popup), so
    # both a user at the terminal and a script get the reason and the exit code.
    printf 'tum: input prompting failed: %s\n' "${err:-$out}" >&2
    return 1
  fi
  _TUM_INPUTS="$out"
  return 0
}

# tum_subst_inputs <string> -> the string with every {{name}} replaced by its
# prompted value (from _TUM_INPUTS). Env values are static and never substituted.
tum_subst_inputs() {
  local str="$1" line name val
  while IFS='=' read -r name val; do
    [[ -n "$name" ]] && str="${str//\{\{$name\}\}/$val}"
  done <<<"${_TUM_INPUTS:-}"
  printf '%s\n' "$str"
}

# tum_apply_env <parsed> -> KEY=VAL lines (one per env key) for split-window -e.
# The file's env keys are applied on top of the inherited environment. With
# use-process-env: yes, a key that also exists in the calling process's
# environment takes the process value (the file provides defaults; the live
# shell wins for variables the user has set).
tum_apply_env() {
  local parsed="$1" upe line key val
  upe="$(tum_defs_get use-process-env <<<"$parsed")"
  while IFS= read -r line; do
    [[ "$line" == "env "* ]] || continue
    key="${line#env }"; key="${key%%=*}"; val="${line#*=}"
    if [[ "$upe" == "yes" ]] && [[ -n "${!key+x}" ]]; then
      val="${!key}"
    fi
    printf '%s=%s\n' "$key" "$val"
  done <<<"$parsed"
}

# tum_argv <args-string> -> sets the global _TUM_ARGV array. Tokenization rule
# (R3, rule B): shell-like split on whitespace; single and double quotes group
# (the quotes themselves are removed); no variable or command expansion; no
# backslash escapes. {{placeholders}} are left literal here and substituted
# PER-TOKEN afterwards, so a quoted placeholder whose value has spaces stays one
# token. No eval / sh -c on the tum side — boundaries are preserved by quoting.
tum_argv() {
  local s="$1" i=0 n ch token="" quote=""
  local -a toks=()
  n=${#s}
  while (( i < n )); do
    ch="${s:i:1}"
    if [[ -n "$quote" ]]; then
      if [[ "$ch" == "$quote" ]]; then quote=""; else token+="$ch"; fi
    else
      case "$ch" in
        \'|\") quote="$ch" ;;
        ' '|$'\t') if [[ -n "$token" ]]; then toks+=("$token"); token=""; fi ;;
        *) token+="$ch" ;;
      esac
    fi
    i=$((i+1))
  done
  [[ -n "$token" ]] && toks+=("$token")
  _TUM_ARGV=("${toks[@]}")
}

# _tum_argv_cmdstr <argv...> -> a single string with each element single-quote
# escaped and joined, so the launch shell parses it back to exactly this argv.
_tum_argv_cmdstr() {
  local e q out="" first=1
  for e in "$@"; do
    q="${e//\'/\'\\\'\'}"
    if [[ $first -eq 1 ]]; then out="'$q'"; first=0; else out="$out '$q'"; fi
  done
  printf '%s\n' "$out"
}

_tum_create_util() {                      # _tum_create_util <host> <cwd> <cmdstr> [side] [env-pairs...]
  local host="$1" cwd="$2" cmdstr="$3" side="${4:-right}"; shift 4
  local envp
  local -a sflags=()
  case "$side" in
    right)  sflags=(-h) ;;
    left)   sflags=(-h -b) ;;
    bottom) sflags=(-v) ;;
    top)    sflags=(-v -b) ;;
    *) _tum_err "tum: bad side '$side'"; return 1 ;;
  esac
  local -a a=(split-window "${sflags[@]}" -F '#{pane_id}' -P -d -t "$host")
  [[ -n "$cwd" ]] && a+=(-c "$cwd")
  for envp in "$@"; do a+=(-e "$envp"); done
  a+=("$cmdstr")
  _tm "${a[@]}"
}

# _tum_create_pooled <cmdstr> <cwd> [env-pairs...] -> pane id, created directly
# in the hidden/pool session (no host split, no flash beside the host). Used by
# `tum borrow --bg` so a backgrounded utility never appears-then-hides: it lands
# in the stash session from the start, @tum-host empty (hidden).
_tum_create_pooled() {
  local cmdstr="$1" cwd="$2"; shift 2
  # FEAT-3: `tum borrow --session X` creates in the NAMED lot X (like --bg, but
  # a user-named stash instead of the default hidden one). Falls back to
  # the default hidden session for plain --bg.
  local hidden
  if [[ -n "${_TUM_POOL_SESSION:-}" ]]; then
    tum_ensure_session "$_TUM_POOL_SESSION" || { _tum_err "tum: cannot create session $_TUM_POOL_SESSION"; return 1; }
    hidden="$_TUM_POOL_SESSION"
  else
    hidden="$(tum_ensure_hidden)"
  fi
  local -a a=(new-window -d -t "$hidden" -P -F '#{pane_id}')
  [[ -n "$cwd" ]] && a+=(-c "$cwd")
  local envp
  for envp in "$@"; do a+=(-e "$envp"); done
  a+=("$cmdstr")
  _tm "${a[@]}"
}

# _tum_create_member <anchor> <side> <size> <cwd> <cmdstr> [env-pairs...] -> new pane id
# side: right|left|top|bottom. size: N% or Nc or N (optional). Created beside the
# anchor at the declared side/size; never a whole-window select-layout.
_tum_create_member() {
  local anchor="$1" side="$2" size="$3" cwd="$4" cmdstr="$5"; shift 5
  local -a sflags=()
  case "$side" in
    right)  sflags=(-h) ;;
    left)   sflags=(-h -b) ;;
    bottom) sflags=(-v) ;;
    top)    sflags=(-v -b) ;;
    *) _tum_err "tum: bad side '$side'"; return 1 ;;
  esac
  [[ -n "$size" && "$size" == *c ]] && size="${size%c}"   # Nc -> N (cells)
  local -a a=(split-window "${sflags[@]}" -F '#{pane_id}' -P -d -t "$anchor")
  [[ -n "$size" ]] && a+=(-l "$size")
  [[ -n "$cwd" ]] && a+=(-c "$cwd")
  local envp
  for envp in "$@"; do a+=(-e "$envp"); done
  a+=("$cmdstr")
  _tm "${a[@]}"
}

_tum_exit_cmdstr() {                       # _tum_exit_cmdstr <policy> <cmdstr> -> cmdstr (wrapped for shell:*)
  # For `shell` and `shell:<cmd>`, append `; exec <shell>` so after the utility's
  # command exits a shell (or the named command) takes over the pane — no dead
  # pane, no remain-on-exit needed. The cmdstr is already a valid sh command
  # string (each token single-quoted), so appending keeps it valid. close/keep/
  # keep:failed pass through unchanged.
  local policy="$1" cmdstr="$2"
  case "$policy" in
    shell)      printf '%s; exec "${SHELL:-bash}"' "$cmdstr" ;;
    shell:*)    printf '%s; exec %s' "$cmdstr" "${policy#shell:}" ;;
    *)          printf '%s' "$cmdstr" ;;
  esac
}
_tum_exit_apply() {                        # _tum_exit_apply <pane> <policy> -> set remain-on-exit for keep/keep:failed
  local pane="$1" policy="$2"
  case "$policy" in
    keep|keep:failed) _tm set-option -p -t "$pane" remain-on-exit on 2>/dev/null || true ;;
  esac
}
# ─── #29: opt-in destination size check (shared by creators + the #28 controller)
# _tum_min_size_check <pane> <min-rows> -> 0 if the pane is large enough (or no
# min / unreachable pane), 1 if too small. <min> is in rows (pane_height). A
# non-numeric or <=0 min means "no minimum"; a dead/absent pane returns 0 so a
# fast-exiting pane is not falsely refused (the race guard handles that).
_tum_min_size_check() {
  local pane="$1" min="${2:-0}" h
  [[ "$min" =~ ^[0-9]+$ ]] || return 0
  (( min > 0 )) || return 0
  h="$(_tm display-message -p -t "$pane" '#{pane_height}' 2>/dev/null)" || return 0
  [[ "$h" =~ ^[0-9]+$ ]] || return 0
  (( h >= min ))
}

# _tum_size_check_run <pane> <name> <declared-min> -> 0 proceed (ok or warned),
# 1 refused (caller kills the just-split pane and returns). The effective minimum
# is the .util's `min-size:` (opts the utility into the check) then the global
# `@tum-min-pane-size`. Mode: `--check-minimum-size` refuses; `--check-size` or
# `@tum-check-small=on` warns; a declared `min-size:` warns even with no flag.
# Returns 0 (no check) when there is no minimum or the check is off.
_tum_size_check_run() {
  local pane="$1" name="$2" declared="${3:-}" min mode h
  min="$declared"
  [[ -n "$min" ]] || min="$(_tm show-options -g -v @tum-min-pane-size 2>/dev/null || true)"
  [[ -n "$min" ]] || return 0
  mode=""
  (( ${_TUM_OPT_CHECK_MIN:-0} )) && mode=refuse
  [[ -z "$mode" ]] && (( ${_TUM_OPT_CHECK_SIZE:-0} )) && mode=warn
  [[ -z "$mode" ]] && case "$(_tm show-options -g -v @tum-check-small 2>/dev/null || true)" in on|1) mode=warn ;; esac
  [[ -z "$mode" && -n "$declared" ]] && mode=warn
  [[ -z "$mode" ]] && return 0
  if ! _tum_min_size_check "$pane" "$min"; then
    h="$(_tm display-message -p -t "$pane" '#{pane_height}' 2>/dev/null || echo "?")"
    printf 'tum borrow: %s destination pane is too small (%s rows < min %s)\n' "$name" "$h" "$min" >&2
    [[ "$mode" == refuse ]] && return 1
  fi
  return 0
}

# ─── #28: interactive preview via a tum-controlled placeholder pane ───────────
# _tum_preview_ctrl_write <file> <outcome-file> <min> <sidefile> — write the bash
# controller that owns the modal key loop in the placeholder pane. Prints a
# one-line marker, moves the pane across sides (o/i = left/right of the host,
# u/d = above/below — geometry rework side cycling), resizes the pane on
# hjkl/HJKL, warns when too small (#29 min), and on Enter writes "place" / on
# q or Esc writes "cancel" to the outcome file (the chosen side goes to
# <sidefile>), then exits. $TMUX_PANE is the placeholder; TUM_SOCKET is
# inherited so `tmux` reaches the right server. One controller, reused by
# borrow/flip --interactive. Echo is OFF while keys are read (the perl twin
# always did; the bash one echoed every keystroke — #28 round 2).
_tum_preview_ctrl_write() {
  local file="$1" out="$2" min="${3:-0}" sidefile="${4:-}" contentfile="${5:-}"
  # Bake the -L socket argument AND the tmux binary path in at generation time
  # (unquoted heredoc expands them here, in the tum process, where TUM_SOCKET /
  # TUM_TMUX are authoritative). The controller pane's own env does NOT reliably
  # carry either (tmux strips unknown vars from pane envs, and the tmux binary
  # need not be on the pane's PATH at all — a bare `tmux` then fails, and a
  # silent `|| true` would swallow the failed join and record a side that never
  # happened). It can also hit the "sessions should be nested with care" wall.
  # contentfile (flip -i): a snapshot of the hidden pane's real content, shown
  # under the banner so you preview what you are about to place.
  local _sock="${TUM_SOCKET:-}"
  local _lflag=""
  [[ -n "$_sock" ]] && _lflag="-L $_sock"
  local _bin="${TUM_TMUX:-tmux}"
  cat > "$file" <<CTRL
#!/bin/bash
out="\$1"; min="\${2:-0}"; sidef="\${3:-}"; contentf="\${4:-}"; pane="\${TMUX_PANE:-}"
tm() { "${_bin}" ${_lflag} "\$@"; }
# \$side is the current side; cycling keys rewrite the placeholder's position
side="\${TUM_PREVIEW_SIDE:-right}"
side_flip() {   # side_flip <newside>: move the placeholder to the other side of the host
  local ns="\$1" hostpl sflags tgt
  [[ -n "\$sidef" ]] || return 0
  # \$sidef holds two lines: 1) the join target (host pane), 2) the current
  # side. side_flip reads line 1 as the target and rewrites both lines.
  tgt="\$(sed -n '1p' "\$sidef" 2>/dev/null)"
  [[ -n "\$tgt" ]] || return 0
  case "\$ns" in
    right) sflags="-h" ;; left) sflags="-h -b" ;;
    bottom) sflags="-v" ;; top) sflags="-v -b" ;;
    *) return 0 ;;
  esac
  # The join is the whole point: only record the new side when it SUCCEEDED.
  # (Verify with the pane's own geometry — pane_left/top reflect the move — so
  # a failed join can never be remembered as a move that never happened.)
  if ! tm join-pane \$sflags -s "\$pane" -t "\$tgt" -d 2>/dev/null; then
    printf 'tum preview: could not move pane to %s (join-pane failed)\n' "\$ns" >&2
    return 1
  fi
  side="\$ns"
  printf '%s\\n%s\\n' "\$tgt" "\$side" > "\$sidef"
}
show() {
  clear
  printf 'tum preview (interactive) — Enter: place   q/Esc: cancel   hjkl/HJKL: resize   o/i: side left/right   u/d: side top/bottom\n'
  # live-content preview: replay the hidden pane's captured content under the banner
  if [[ -n "\$contentf" && -s "\$contentf" ]]; then printf '%s\n' '── content ──'; cat "\$contentf"; fi
}
stty -echo -icanon 2>/dev/null || true
trap 'stty echo icanon 2>/dev/null' EXIT
show
echo   # blank line between the content preview and the key loop's reprints
while IFS= read -rn1 k; do
  case "\$k" in
    h) tm resize-pane -t "\$pane" -L 1;; j) tm resize-pane -t "\$pane" -D 1;;
    k) tm resize-pane -t "\$pane" -U 1;; l) tm resize-pane -t "\$pane" -R 1;;
    H) tm resize-pane -t "\$pane" -L 5;; J) tm resize-pane -t "\$pane" -D 5;;
    K) tm resize-pane -t "\$pane" -U 5;; L) tm resize-pane -t "\$pane" -R 5;;
    o) side_flip left;; i) side_flip right;;
    u) side_flip top;; d) side_flip bottom;;
    q) printf 'cancel\n' > "\$out"; exit 0;;
    \$'\e') if IFS= read -t 0.1 -rn1 k2 && [[ -n "\$k2" ]]; then :; else printf 'cancel\n' > "\$out"; exit 0; fi;;
    '') printf 'place\n' > "\$out"; exit 0;;
  esac
  if [[ "\$min" =~ ^[0-9]+\$ ]] && (( min > 0 )); then
    hh="\$(tm display-message -p -t "\$pane" '#{pane_height}' 2>/dev/null)"
    if [[ "\$hh" =~ ^[0-9]+\$ ]] && (( hh < min )); then show; printf '  too small (%s rows < min %s)\n' "\$hh" "\$min"; fi
  fi
done
CTRL
  [[ -n "$sidefile" ]] || return 0
}
# _tum_capture_content <pane> -> temp file path with the pane's visible screen
# (live-content preview for flip -i). Trailing blanks are squeezed and the
# replay is capped at 8 lines so the banner + content always fit the
# placeholder's screen without scrolling it away. An all-blank screen returns
# an EMPTY file (caller shows no content section). Fails (rc 1, no file) only
# if even the capture command fails.
_tum_capture_content() {
  local f
  f="$(mktemp)" || return 1
  if ! _tm capture-pane -p -t "$1" -S -100 > "$f" 2>/dev/null; then rm -f "$f"; return 1; fi
  # strip trailing blank lines; keep at most 8 content lines (banner room)
  printf '%s' "$(grep -v '^[[:space:]]*$' "$f" | head -8)" > "$f"
  printf '%s' "$f"
}
# _tum_preview_restore <snapshot> — resize each pane back to its captured
# width×height. Used on cancel so the window returns to its pre-preview layout.
_tum_preview_restore() {
  local line pid l t w h
  while read -r pid l t w h; do
    [[ -n "$pid" ]] || continue
    _tm resize-pane -t "$pid" -x "$w" -y "$h" 2>/dev/null || true
  done <<<"$1"
}
_tum_borrow_create() {                    # _tum_borrow_create <name> <host> [home] -> new pane id
  local name="$1" host="$2" home="${3:-}" def parsed cmd args cwd pane slot declared side
  if [[ -n "${_TUM_DEFFILE:-}" ]]; then
    def="$_TUM_DEFFILE"
    [[ -f "$def" ]] || { _tum_err "tum borrow: no such definition file: $def"; return 1; }
  else
    def="$(tum_defs_path "$name")" || { _tum_err "tum borrow: no definition for '$name'"; return 1; }
  fi
  parsed="$(tum_defs_parse "$def")"
  [[ -z "${_TUM_SETS:-}" ]] || parsed="$(tum_defs_apply_set "$parsed" "$_TUM_SETS")"
  cmd="$(tum_defs_get command <<<"$parsed")"
  [[ -n "$cmd" ]] || { _tum_err "tum borrow: '$name' has no command"; return 1; }
  args="$(tum_defs_get args <<<"$parsed")"
  cwd="$(tum_defs_get cwd <<<"$parsed")"
  tum_prompt_inputs "$parsed" || return 1            # prompt before any tmux mutation
  cmd="$(tum_subst_inputs "$cmd")"                   # command/cwd are single values
  cwd="$(tum_subst_inputs "$cwd")"
  tum_validate "$cmd" "$parsed" || { _tum_err "tum borrow: command '$cmd' not found or not executable"; return 1; }
  tum_argv "$args"                                    # tokenize args (placeholders literal)
  local -a argv=("$cmd") tok
  for tok in "${_TUM_ARGV[@]}"; do argv+=("$(tum_subst_inputs "$tok")"); done   # per-token subst
  local cmdstr; cmdstr="$(_tum_argv_cmdstr "${argv[@]}")"
  local exitv; exitv="$(tum_defs_get exit <<<"$parsed")"; exitv="${exitv:-close}"
  cmdstr="$(_tum_exit_cmdstr "$exitv" "$cmdstr")"     # shell:* wraps the command
  local -a enva=() envp
  while IFS= read -r envp; do enva+=("$envp"); done <<<"$(tum_apply_env "$parsed")"
  side="${_TUM_OPT_POSITION:-$(_tum_default_side)}"
  local bg="${_TUM_OPT_BG:-0}"
  if (( bg )); then
    # --bg: create directly in the pool (hidden session); no host split, no flash.
    pane="$(_tum_create_pooled "$cmdstr" "$cwd" "${enva[@]}")" || { _tum_err "tum borrow: split failed"; return 1; }
  else
    pane="$(_tum_create_util "$host" "$cwd" "$cmdstr" "$side" "${enva[@]}")" || { _tum_err "tum borrow: split failed"; return 1; }
  fi
  # #29: opt-in destination size check. Skip --bg (the pane lives in the hidden
  # pool until flipped; its size there is not the destination size). On refuse
  # the just-split pane is killed cleanly — no state stamped yet, no @tum-* cruft.
  if (( ! bg )); then
    local _dmin; _dmin="$(tum_defs_get min-size <<<"$parsed")"
    _tum_size_check_run "$pane" "$name" "$_dmin" || { _tm kill-pane -t "$pane" 2>/dev/null || true; return 1; }
  fi
  _tum_exit_apply "$pane" "$exitv"                    # FIRST: set remain-on-exit before a fast command can exit
  # race guard: a fast-exiting command (e.g. `tail -f /missing/file`) can close
  # the pane BEFORE we stamp state. Stamping a destroyed pane then floods stderr
  # with one "no such pane: %N" per @tum-* option (~11). Probe existence — a
  # dead-but-present keep-pane (remain-on-exit) still probes ok; a destroyed
  # close-pane fails — and fail clean with a hint instead of flooding. Skipped
  # under --dry-run (the probe is a real tmux read that fails for the empty
  # dry-run pane id, which would short-circuit before state_init and hide the
  # set-option/resize the trace is meant to show).
  if (( ! ${_TUM_OPT_DRY_RUN:-0} )) && ! _tm display-message -p -t "$pane" '#{pane_id}' >/dev/null 2>&1; then
    echo "tum borrow: '$name' exited immediately (pane $pane closed before state was stamped); check the command/args — e.g. a missing file or path, or a command that is not long-running" >&2
    return 1
  fi
  declared="$(tum_defs_get slot <<<"$parsed")"        # post-override parsed rep
  declared="${_TUM_TAG:-$declared}"                   # --tag wins over --set slot=
  slot="$(tum_slot_for "$host" "$declared")"
  # bg: stamp @tum-host="" (hidden — the pane is in the pool, not beside the host).
  local sthost="$host"; (( bg )) && sthost=""
  tum_state_init "$pane" "$name" "$sthost" "$home" "$slot" "" "defined" "" "" "$exitv"
  tum_state_set "$pane" position "$side"              # sticky side: flip/unpark rejoin here, not the -h default
  # per-utility restore policy (geometry rework): `restore-policy: restore|follow`
  # in the .util stamps the pane-scope override for every later show.
  local _rp; _rp="$(tum_defs_get restore-policy <<<"$parsed")"
  case "$_rp" in restore|follow) tum_state_set "$pane" restorepolicy "$_rp" ;; esac
  [[ -n "${_TUM_POOL_SESSION:-}" ]] && tum_state_set "$pane" session "$_TUM_POOL_SESSION"   # FEAT-3: borrow --session X → pane belongs to lot X
  _tum_result "$pane"
}

# _tum_adhoc_create <host> <home> <name> <cmd...> -> pane id. Run an adhoc
# command (no .util file) as a managed pane: validate the command, build a
# single quoted launch string, split a pane, and stamp src=adhoc. <home> is the
# host id for owned (tum borrow --owned --) or empty for pool (tum borrow --).
_tum_adhoc_create() {
  local host="$1" home="$2" name="$3"; shift 3
  local cmdstr pane slot side bg="${_TUM_OPT_BG:-0}"
  tum_validate "$1" "" || { _tum_err "tum: adhoc command not found: $1"; return 1; }
  cmdstr="$(_tum_argv_cmdstr "$@")"
  side="${_TUM_OPT_POSITION:-$(_tum_default_side)}"
  if (( bg )); then
    # --bg: create directly in the pool (hidden session); no host split, no flash.
    pane="$(_tum_create_pooled "$cmdstr" "")" || { _tum_err "tum: adhoc split failed"; return 1; }
  else
    pane="$(_tum_create_util "$host" "" "$cmdstr" "$side")" || { _tum_err "tum: adhoc split failed"; return 1; }
  fi
  # race guard (same as _tum_borrow_create): a fast-exiting adhoc command can
  # close the pane before state is stamped.
  if ! _tm display-message -p -t "$pane" '#{pane_id}' >/dev/null 2>&1; then
    echo "tum: adhoc command '$1' exited immediately (pane $pane closed before state was stamped)" >&2
    return 1
  fi
  slot="$(tum_slot_for "$host" "${_TUM_TAG:-}")"
  # bg: stamp @tum-host="" (hidden — the pane is in the pool, not beside the host).
  local sthost="$host"; (( bg )) && sthost=""
  tum_state_init "$pane" "$name" "$sthost" "$home" "$slot" "" "adhoc" "" ""
  tum_state_set "$pane" position "$side"              # sticky side: flip/unpark rejoin here, not the -h default
  [[ -n "${_TUM_POOL_SESSION:-}" ]] && tum_state_set "$pane" session "$_TUM_POOL_SESSION"   # FEAT-3: borrow --session X → pane belongs to lot X
  _tum_result "$pane"
}

_tum_layout_reuse_target() {               # _tum_layout_reuse_target <name> <host> -> a hidden reusable pane id (empty + rc1)
  # A hidden managed pane named <name> that this host may show: pool (no home)
  # or owned-by-this-host, not on the push stack. Used by layout `reuse=yes` to
  # bring an existing instance into a group instead of spawning a duplicate.
  local name="$1" host="$2" line id utilv hostv homev pushv
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    utilv="${_TUM_REC[util]}"
    [[ "$utilv" == "$name" ]] || continue
    hostv="${_TUM_REC[host]}";   [[ -z "$hostv" ]] || continue   # hidden only
    pushv="${_TUM_REC[push]}";   [[ -z "$pushv" ]] || continue   # not on the push stack
    homev="${_TUM_REC[home]}"
    [[ -z "$homev" || "$homev" == "$host" ]] || continue         # pool or owned-by-this-host
    printf '%s\n' "$id"; return 0
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  return 1
}

_tum_layout_existing() {                  # _tum_layout_existing <name> <host> -> "state\tpane" (shown|hidden), empty if none
  # The idempotent layout borrow uses this: find any existing instance of <name>
  # this host may reuse — a hidden pool/owned pane (preferred; joined beside the
  # anchor) OR a pane already shown for this host (re-stamped in place, no split).
  # Not on the push stack. Empty + rc1 = none, so the caller creates fresh.
  local name="$1" host="$2" line id utilv hostv homev pushv
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    utilv="${_TUM_REC[util]}"
    [[ "$utilv" == "$name" ]] || continue
    hostv="${_TUM_REC[host]}"; homev="${_TUM_REC[home]}"; pushv="${_TUM_REC[push]}"
    [[ -z "$pushv" ]] || continue          # not on the push stack
    if [[ -n "$hostv" ]]; then             # shown — only if it belongs to this host
      [[ "$hostv" == "$host" ]] || continue
      printf 'shown\t%s\n' "$id"; return 0
    fi
    # hidden: pool (no home) or owned-by-this-host
    [[ -z "$homev" || "$homev" == "$host" ]] || continue
    printf 'hidden\t%s\n' "$id"; return 0
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  return 1
}

# _tum_borrow_layout <name> <host> [home] -> the group slot. Resolves every member
# definition, prompts all inputs, and validates before any tmux mutation; then
# _tum_expand_env <string> -> string with $VAR / ${VAR:-default} env refs
# expanded. Used by the layout member command= handler so a member can run
# $EDITOR, $SHELL, etc. The layout file is user-controlled (trusted — command=
# already runs arbitrary commands); the value is re-quoted before eval, so this
# only expands variable refs (no command substitution).
_tum_expand_env() {
  local s="$1"
  [[ "$s" == *'$'* ]] || { printf '%s' "$s"; return; }
  local _esc="${s//\\/\\\\}"; _esc="${_esc//\"/\\\"}"
  eval "printf '%s' \"$_esc\"" 2>/dev/null || printf '%s' "$s"
}

# creates member panes incrementally beside their anchor (host or a prior member)
# at the declared side/size. Each member gets its own slot; the group gets one
# slot, encoded in lay as <layout_id>:<group_slot>.
_tum_borrow_layout() {
  local name="$1" host="$2" home="${3:-}" def parsed lid
  if [[ -n "${_TUM_DEFFILE:-}" ]]; then
    def="$_TUM_DEFFILE"
    [[ -f "$def" ]] || { _tum_err "tum borrow: no such layout file: $def"; return 1; }
  else
    def="$(tum_defs_path "$name")" || { _tum_err "tum borrow: no definition for '$name'"; return 1; }
  fi
  [[ "$def" == *.layout ]] || { _tum_err "tum borrow: '$name' is not a layout"; return 1; }
  parsed="$(tum_defs_parse "$def")"
  lid="$(tum_layout_id "$def")"
  tum_layout_validate <<<"$parsed" || return 1
  local -a members=() m
  while IFS= read -r m; do members+=("$m"); done < <(tum_layout_members <<<"$parsed")
  [[ ${#members[@]} -gt 0 ]] || { _tum_err "tum borrow: layout '$name' has no members"; return 1; }

  # Phase 1: resolve + validate + prompt inputs for every member — NO tmux mutation.
  local -a minputs=()
  local i mdef mparsed cmd mcmd_layout
  for ((i=0; i<${#members[@]}; i++)); do
    m="${members[i]}"
    mcmd_layout="$(tum_layout_get "$m" command <<<"$parsed")"
    if [[ -n "$mcmd_layout" ]]; then
      # expand $VAR / ${VAR:-default} env refs so a member can run the user's
      # $EDITOR, $SHELL, etc. (the layout file is user-controlled/trusted).
      mcmd_layout="$(_tum_expand_env "$mcmd_layout")"
      tum_argv "$mcmd_layout"                       # tokenize the adhoc command line
      local ftok="${_TUM_ARGV[0]:-}"
      [[ -n "$ftok" ]] || { _tum_err "tum borrow: member '$m' has an empty command"; return 1; }
      tum_validate "$ftok" "" || { _tum_err "tum borrow: member '$m' command '$ftok' not found"; return 1; }
      minputs[i]=""                                 # adhoc members declare no inputs
    else
      # #11: an explicit utility=<name> names the .util (the member name may
      # differ from the utility it runs); otherwise the member name is it.
      local mutil uname
      mutil="$(tum_layout_get "$m" utility <<<"$parsed")"; uname="${mutil:-$m}"
      mdef="$(_tum_member_def "$uname")" || { _tum_err "tum borrow: layout member '$m'${mutil:+ (utility '$mutil')} has no definition (looked in ~/.config/tum and beside the layout file)"; return 1; }
      [[ "$mdef" == *.util ]] || { _tum_err "tum borrow: layout member '$m' is not a utility"; return 1; }
      mparsed="$(tum_defs_parse "$mdef")"
      cmd="$(tum_defs_get command <<<"$mparsed")"
      [[ -n "$cmd" ]] || { _tum_err "tum borrow: member '$m' has no command"; return 1; }
      tum_prompt_inputs "$mparsed" || return 1            # prompt; cancelled -> abort before mutation
      minputs[i]="${_TUM_INPUTS}"
      cmd="$(tum_subst_inputs "$cmd")"
      tum_validate "$cmd" "$mparsed" || { _tum_err "tum borrow: member '$m' command '$cmd' not found"; return 1; }
    fi
  done

  # Phase 2: create members incrementally beside their anchors (each gets its own
  # slot), then pick the group slot from what remains free, and stamp lay. A
  # member with `reuse=yes` reuses a hidden instance of its utility if one is
  # available to this host (joined beside its anchor); otherwise it is created
  # fresh and a note is printed. `command=<cmd>` members are ad-hoc (no .util).
  declare -A pane_of=(); pane_of[host]="$host"
  local -a mpanes=()
  local anchor side size anchorpane pane mslot args cwd tok envp mcmd_layout reuse existing cmdstr exitv
  local -a argv=() ea=()
  for ((i=0; i<${#members[@]}; i++)); do
    m="${members[i]}"
    mcmd_layout="$(tum_layout_get "$m" command <<<"$parsed")"
    if [[ -n "$mcmd_layout" ]]; then
      # ad-hoc member: command comes from the layout line; inherit cwd/env.
      # expand $VAR / ${VAR:-default} (same as Phase 1 — the editor runs $EDITOR).
      mcmd_layout="$(_tum_expand_env "$mcmd_layout")"
      _TUM_INPUTS=""
      tum_argv "$mcmd_layout"
      argv=("${_TUM_ARGV[@]}")
      cmdstr="$(_tum_argv_cmdstr "${argv[@]}")"
      cwd=""; ea=()
      exitv="close"
    else
      # #11: resolve by explicit utility=<name> (else member name); layout
      # args=/cwd= override the .util's defaults.
      local mutil2 uname2 largs lcwd
      mutil2="$(tum_layout_get "$m" utility <<<"$parsed")"; uname2="${mutil2:-$m}"
      mdef="$(_tum_member_def "$uname2")"
      mparsed="$(tum_defs_parse "$mdef")"
      _TUM_INPUTS="${minputs[i]}"
      cmd="$(tum_defs_get command <<<"$mparsed")"
      args="$(tum_defs_get args <<<"$mparsed")"
      cwd="$(tum_defs_get cwd <<<"$mparsed")"
      largs="$(tum_layout_get "$m" args <<<"$parsed")"
      lcwd="$(tum_layout_get "$m" cwd <<<"$parsed")"
      [[ -n "$largs" ]] && args="$largs"
      [[ -n "$lcwd" ]] && cwd="$lcwd"
      cmd="$(tum_subst_inputs "$cmd")"
      cwd="$(tum_subst_inputs "$cwd")"
      tum_argv "$args"
      argv=("$cmd")
      for tok in "${_TUM_ARGV[@]}"; do argv+=("$(tum_subst_inputs "$tok")"); done
      cmdstr="$(_tum_argv_cmdstr "${argv[@]}")"
      ea=()
      while IFS= read -r envp; do ea+=("$envp"); done <<<"$(tum_apply_env "$mparsed")"
      exitv="$(tum_defs_get exit <<<"$mparsed")"; exitv="${exitv:-close}"
      cmdstr="$(_tum_exit_cmdstr "$exitv" "$cmdstr")"
    fi
    anchor="$(tum_layout_get "$m" anchor <<<"$parsed")"
    side="$(tum_layout_get "$m" side <<<"$parsed")"
    size="$(tum_layout_get "$m" size <<<"$parsed")"
    anchorpane="${pane_of[$anchor]:-}"
    [[ -n "$anchorpane" ]] || { _tum_err "tum borrow: member '$m' anchor '$anchor' not yet created"; return 1; }
    # Idempotent (0.10.0): before creating, reuse any existing instance of this
    # member for this host — shown OR hidden — so a second `tum borrow <layout>`
    # rejoins instead of duplicating. `reuse=yes` is now the default behavior.
    local _found _fstate _fpane
    _found="$(_tum_layout_existing "$m" "$host")"
    # geometry rework: members carry their placement (side + anchor + declared
    # size) so a group toggle rejoins each member beside its ORIGINAL anchor
    # at its ORIGINAL size — not a plain 50/50 join beside the host.
    if [[ -n "$_found" ]]; then
      _fstate="${_found%%$'\t'*}"; _fpane="${_found#*$'\t'}"
      if [[ "$_fstate" == "hidden" ]]; then
        _tum_join_sized "$_fpane" "$anchorpane" "$side" "$size" \
          || _tm_join "$_fpane" "$anchorpane" \
          || { _tum_err "tum borrow: member '$m' reuse join failed"; return 1; }
      fi
      mslot="$(tum_slot_for "$host")"
      tum_state_set "$_fpane" util "$m"
      tum_state_set "$_fpane" host "$host"
      tum_state_set "$_fpane" home "$home"
      tum_state_set "$_fpane" slot "$mslot"
      tum_state_set "$_fpane" exit "$exitv"
      _tum_exit_apply "$_fpane" "$exitv"
      (( ${_TUM_OPT_VERBOSE:-0} )) && echo "tum borrow: reusing existing '$_fstate' instance of member '$m'" >&2
      pane="$_fpane"
    else
      pane="$(_tum_create_member "$anchorpane" "$side" "$size" "$cwd" "$cmdstr" "${ea[@]}")" \
        || { _tum_err "tum borrow: member '$m' split failed"; return 1; }
      _tum_exit_apply "$pane" "$exitv"
      # race guard (same as _tum_borrow_create): a fast-exiting member command
      # can close the pane before state is stamped.
      if ! _tm display-message -p -t "$pane" '#{pane_id}' >/dev/null 2>&1; then
        echo "tum borrow: member '$m' exited immediately (pane $pane closed before state was stamped); check its command/args" >&2
        return 1
      fi
      mslot="$(tum_slot_for "$host")"
      tum_state_init "$pane" "$m" "$host" "$home" "$mslot" "" "defined" "" "" "$exitv"
    fi
    # member placement state (sticky side + anchor + live geometry), for the
    # group toggle path in _tum_flip_one's group branch and reuse joins above
    tum_state_set "$pane" position "$side"
    tum_geom_capture "$pane"
    tum_state_set "$pane" anchor "$anchorpane"
    pane_of["$m"]="$pane"
    mpanes[i]="$pane"
  done
  # the group slot: a free slot distinct from every member slot, stamped on all.
  local gslot; gslot="$(tum_slot_for "$host" "${_TUM_TAG:-}")"
  for ((i=0; i<${#members[@]}; i++)); do
    tum_state_set "${mpanes[i]}" layout "$lid:$gslot"
  done

  # focus: the named member, or the host (default — N9: host is a no-op on borrow).
  local focus; focus="$(tum_layout_focus "$def")"
  if [[ "$focus" != "host" && -n "${pane_of[$focus]:-}" ]]; then
    _tm select-pane -t "${pane_of[$focus]}"
  fi
  _tum_result "$gslot"
}



tum_geom_restore() {                       # tum_geom_restore <pane> -> legacy exact resize (kept for callers that explicitly want it)
  local pane="$1" g W H
  g="$(tum_state_get "$pane" geometry 2>/dev/null)" || return 0
  [[ -z "$g" ]] && return 0
  W="${g%x*}"; H="${g#*x}"
  _tm resize-pane -t "$pane" -x "$W" -y "$H" 2>/dev/null || true
}

# ─── geometry rework: policy engine + sized joins ────────────────────────────
# _tum_geom_floor <pane> -> the minimum cols/rows any pane may be squeezed to by
# a tum restore, from @tum-min-pane-size (default 20x6). A restore may resize
# its OWN pane below the floor (the pane asked for it) but never a NEIGHBOR.
_tum_geom_floor() {
  local m="$(_tm show-options -g -v @tum-min-pane-size 2>/dev/null || true)" w h
  if [[ "$m" =~ ^([0-9]+)x([0-9]+)$ ]]; then printf '%sx%s' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
  else printf '20x6'; fi
}

# _tum_geom_policy <pane> [host] -> "restore" | "follow" (the default policy a
# show applies, before any --strict/--interactive override).
#   restore — the window dims recorded at capture still match today's: the
#             recorded geometry is meaningful again; rejoin at the recorded
#             size (absolute cells via join -l).
#   follow  — the window changed since capture (resized, panes closed/opened):
#             the recorded absolute size describes a window that no longer
#             exists; rejoin at the recorded FRACTION of today's window
#             (geompct), so the pane keeps its proportional place without
#             fighting the current arrangement.
# Overrides (checked by callers): @tum-restore-policy = restore|follow wins
# per-pane; the global @tum-restore-policy; --strict forces restore; an
# explicit --size/--position forces the given placement.
_tum_geom_policy() {
  local pane="$1" g
  # unchanged-window detection: recorded windims vs the HOST window's live dims
  # (the pane itself sits in the lot while hidden, so its own window is the
  # lot's 200x100 — always compare against the host's window, argument $2).
  g="$(tum_state_get "$pane" geometry 2>/dev/null)" || return 0
  [[ -z "$g" ]] && { printf 'follow'; return 0; }   # never captured -> nothing to restore
  local wd live
  wd="$(tum_state_get "$pane" windims 2>/dev/null)" || true
  live=""
  [[ -n "${2:-}" ]] && live="$(_tm display-message -p -t "$2" '#{window_width}x#{window_height}' 2>/dev/null)" || true
  [[ -n "$live" && "$live" == "$wd" ]] && printf 'restore' || printf 'follow'
}

# _tum_join_sized <pane> <target> <side> <size-spec> -> join-pane with -l <size>
# (cells or percent) so the pane lands at the chosen size in ONE atomic step —
# no 50/50 join followed by a stealing resize-pane (the flash + neighbor-squash
# of the old model). <size-spec> forms: "WxH" (the SIDE-relevant dimension
# applies: W for right/left, H for top/bottom), "Wp%xHp%" (the same rule,
# percent of the window), "W"/"W%" (a single dimension), "" (tmux 50/50).
# Returns 0 on success; rc 1 if every attempt failed.
_tum_join_sized() {
  local pane="$1" tgt="$2" side="$3" size="$4" flags W H
  flags="$(_tum_side_flags "$side" 2>/dev/null)" || flags="-h"
  local -a base=(join-pane)
  # shellcheck disable=SC2086
  base+=($flags)
  case "$side" in top|bottom) side=top ;; *) side=right ;; esac
  local axis=w
  [[ "$side" == top ]] && axis=h
  local -a withl=()
  if [[ "$size" =~ ^([0-9]+)%x([0-9]+)%$ ]]; then
    if [[ "$axis" == w ]]; then withl=(-l "${BASH_REMATCH[1]:-0}%"); else withl=(-l "${BASH_REMATCH[2]:-0}%"); fi
  elif [[ "$size" =~ ^([0-9]+)x([0-9]+)$ ]]; then
    if [[ "$axis" == w ]]; then withl=(-l "${BASH_REMATCH[1]:-0}"); else withl=(-l "${BASH_REMATCH[2]:-0}"); fi
  elif [[ "$size" =~ ^([0-9]+)%$ ]]; then
    withl=(-l "${BASH_REMATCH[1]:-0}%")
  elif [[ "$size" =~ ^[0-9]+$ ]]; then
    withl=(-l "$size")
  fi
  _tm "${base[@]}" "${withl[@]}" -s "$pane" -t "$tgt" -d 2>/dev/null \
    || _tm "${base[@]}" -s "$pane" -t "$tgt" -d 2>/dev/null \
    || return 1
  return 0
}

# _tum_geom_join_size <pane> <host> [policy] -> the -l size spec a show of
# <pane> beside <host> should join at (echoed; EMPTY = plain 50/50 join).
# RESTORE: the recorded absolute WxH, floor-clamped so the join never asks for
# more than (window - floor). FOLLOW: empty — the window changed since
# capture, so the recorded absolute size describes a window that no longer
# exists; the pane takes a fair share (tmux's 50/50) of its anchor's region
# and nothing else is resized (U3: never force the old tree onto today's).
_tum_geom_join_size() {
  local pane="$1" host="$2" policy="${3:-}"
  [[ -z "$policy" ]] && policy="$(_tum_geom_policy "$pane" "$host")"
  local g W H floor fw fh winw winh
  [[ "$policy" == restore ]] || return 0
  g="$(tum_state_get "$pane" geometry 2>/dev/null)" || return 0
  [[ -z "$g" ]] && return 0
  if [[ "$g" =~ ^([0-9]+)x([0-9]+)$ ]]; then
    W="${BASH_REMATCH[1]:-0}"; H="${BASH_REMATCH[2]:-0}"
    floor="$(_tum_geom_floor)"
    fw="${floor%x*}"; fh="${floor#*x}"
    winw="$(_tm display-message -p -t "$host" '#{window_width}' 2>/dev/null)" || return 0
    winh="$(_tm display-message -p -t "$host" '#{window_height}' 2>/dev/null)" || return 0
    [[ "$winw" =~ ^[0-9]+$ ]] || return 0
    [[ "$winh" =~ ^[0-9]+$ ]] || return 0
    (( W > winw - fw )) && W=$(( winw - fw ))
    (( H > winh - fh )) && H=$(( winh - fh ))
    printf '%sx%s' "$W" "$H"
  fi
  return 0
}

_tum_flip_show() {                         # _tum_flip_show <pane> <host> [nogeom] -> unpark beside host (geom rides the join)
  # geometry rework: tum_unpark itself joins at the policy-chosen size
  # (restore = recorded cells, follow = recorded percent), so the old
  # post-hoc tum_geom_restore hard resize is GONE — that resize was the
  # neighbor-squashing bug. The legacy [nogeom] third arg is accepted and
  # ignored (group flips no longer need it: sized joins do not fight).
  tum_unpark "$1" "$2" || return 1
}
_tum_hidden_reusable() {                   # _tum_hidden_reusable <host> -> hidden pane ids reusable by host
  # Hidden panes (host empty) not on the push stack, available to this host:
  # pool utilities (home empty — any host) and owned ones (home == this host).
  local host="$1" id line hostv homev pushv allhost
  local -a hidden=()
  local -A _TUM_REC=()
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"
    [[ -z "$hostv" ]] || continue            # hidden only
    pushv="${_TUM_REC[push]}"
    [[ -z "$pushv" ]] || continue            # not on the push stack
    _tum_is_toggle_pane "$id" && continue    # toggle panes are managed by `tum toggle`, not flip
    homev="${_TUM_REC[home]}"
    [[ -z "$homev" || "$homev" == "$host" ]] || continue
    hidden+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  (( ${#hidden[@]} )) && printf '%s\n' "${hidden[@]}"
}

_tum_hidden_parked_for() {                   # _tum_hidden_parked_for <host> -> hidden pane ids parked BY this host
  # Like _tum_hidden_reusable but stricter: only hidden utilities whose parkhost
  # is this host. Used by `tum status` so the host glyph appears ONLY on the pane
  # that actually parked the utility — not on every pane whenever a pool utility
  # happens to be parked (issue A1). Reuse/borrow still use _tum_hidden_reusable
  # (pool utilities ARE reusable by any host); this helper is for the glyph only.
  local host="$1" id line hostv parkhostv
  local -a hidden=()
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"
    [[ -z "$hostv" ]] || continue            # hidden only
    pushv="${_TUM_REC[push]}"
    [[ -z "$pushv" ]] || continue            # not on the push stack (managed by `tum pop`)
    parkhostv="${_TUM_REC[parkhost]}"
    [[ "$parkhostv" == "$host" ]] || continue # parked BY this host specifically
    hidden+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  (( ${#hidden[@]} )) && printf '%s\n' "${hidden[@]}"
}

# _tum_position <pane> <host> <side> -> rejoin the pane beside the host on the
# new side (right|left|top|bottom). The pane parks in the hidden session, then
# rejoins with the matching join-pane flags; the process survives (same pid).
# The new geometry is captured into geom so later flips restore it.
# _tum_side_flags <side> -> join-pane flags for that side (right=-h, left=-h -b,
# bottom=-v, top=-v -b). Echoed as a space-separated list on stdout.
_tum_side_flags() {
  case "$1" in
    right)  printf -- '-h' ;;
    left)   printf -- '-h -b' ;;
    bottom) printf -- '-v' ;;
    top)    printf -- '-v -b' ;;
    *)      return 1 ;;
  esac
}
# _tum_flip_target <token> -> flip one target (A3: slot-first resolution).
# Resolution order (D3=a): exact slot -> exact util -> slot prefix -> util prefix.
# Slots are globally unique, so exact-slot yields at most one; exact-util and
# the prefix levels can yield many. 0 hits -> error; 1 hit -> flip directly;
# >=2 hits -> picker. --picker forces the picker even on a single hit.
# The A2 layout-group rule still applies on a util-name multi-match: a bare
# namespace errors without --group, flips all with --group.
_tum_flip_target() {
  local token="$1" host hostv
  host="$(tum_current_pane)"

  # --- collect hits at each priority level in one scan ---
  local -a slot_exact=() util_exact=() slot_pref=() util_pref=()
  local line id slotv utilv layv ns name part matched
  local -A _TUM_REC=()
  while IFS=$'\t' read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    slotv="${_TUM_REC[slot]}"; utilv="${_TUM_REC[util]}"; layv="${_TUM_REC[layout]}"
    ns="${layv%%:*}"
    if [[ -n "$ns" ]]; then name="$ns:$utilv"; else name="$utilv"; fi
    # 1. exact slot
    [[ "$slotv" == "$token" ]] && slot_exact+=("$id") && continue
    # 2. exact util (full name or any : part)
    matched=0; IFS=':' read -ra _parts <<<"$name"
    for part in "${_parts[@]}"; do [[ "$part" == "$token" ]] && { matched=1; break; }; done
    (( matched )) && util_exact+=("$id") && continue
    # 3. slot prefix (slot starts with token, is longer, and is non-empty)
    [[ -n "$slotv" && "$slotv" == "$token"* ]] && slot_pref+=("$id") && continue
    # 4. util prefix (reuse _tum_name_matches glob logic)
    _tum_name_matches "$token" "$name" && util_pref+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")

  # --- pick the first non-empty level (or all of them with --picker) ---
  local -a hits=(); local level=""
  if (( ${_TUM_OPT_PICKER:-0} )); then
    # --picker: gather every candidate across all levels (dedup by pane id)
    local -A seen=()
    for id in "${slot_exact[@]}" "${util_exact[@]}" "${slot_pref[@]}" "${util_pref[@]}"; do
      [[ -n "${seen[$id]+x}" ]] || { seen[$id]=1; hits+=("$id"); }
    done
    level="picker"
  else
    if (( ${#slot_exact[@]} )); then hits=("${slot_exact[@]}"); level="slot-exact"
    elif (( ${#util_exact[@]} )); then hits=("${util_exact[@]}"); level="util"
    elif (( ${#slot_pref[@]} )); then hits=("${slot_pref[@]}"); level="slot-prefix"
    elif (( ${#util_pref[@]} )); then hits=("${util_pref[@]}"); level="util"; fi
  fi

  # exact-slot (globally unique -> exactly one) -> delegate to _tum_flip_one,
  # which enforces the owned/home/push/toggle/group rules the direct flip below
  # does NOT check. Without this, `tum flip <slot>` from a non-home host would
  # hide an owned pane it must not touch (test 13), and pushed/toggle panes
  # would be flippable (tests 17 / toggle-skip).
  if [[ "$level" == "slot-exact" ]]; then
    _tum_flip_one "$token"
    return $?
  fi

  case "${#hits[@]}" in
    0) # no existing pane matches the token. If the token names a DEFINED
       # utility/layout (in ~/.config/tum), borrow (create + show) it — flip's
       # job is "show me this", and a missing instance is just "not yet created".
       # The resolution order above already won on any existing pane, so this
       # only fires when nothing is instantiated. flip lacks borrow's create-time
       # options (--position/--tag/--set/--owned/--bg), so the instance is made
       # with defaults; use `tum borrow` directly to control creation.
       # BUG-2: a FILE PATH (./dev.layout, /abs/x.util, ~/x/dev.layout) is passed
       # straight to `tum borrow` (borrow accepts paths; flip did not). A config-
       # dir name with a .util/.layout suffix is stripped so 'dev' == 'dev.layout'.
       if [[ -n "$token" ]]; then
         local _base="$token"
         if [[ "$_base" == /* || "$_base" == ~/* || "$_base" == ./* || "$_base" == ../* || "$_base" == */* ]]; then
           tum borrow "$_base"; return $?
         fi
         case "$_base" in *.util) _base="${_base%.util}";; *.layout) _base="${_base%.layout}";; esac
         if tum_defs_path "$_base" >/dev/null 2>&1; then
           tum borrow "$_base"; return $?
         fi
       fi
       # else fall back to _tum_flip_one (GROUP slots like layout:<token>, and
       # the context-aware no-token path; without this, `tum flip <gslot>` on an
       # adopted group would error instead of group-toggling — test 39 E2).
       _tum_flip_one "$token"
       return $? ;;
    1)
      local pane="${hits[0]}"
      # --picker on a single hit still shows the popup (D3)
      if [[ "$level" == "picker" ]]; then
        local pick
        pick="$(_tum_pick_multi "flip: pick a pane" "${hits[@]}")" || return 1
        [[ -n "$pick" ]] || return 1
        pane="$(head -1 <<<"$pick")"
      fi
      hostv="$(tum_state_get "$pane" host 2>/dev/null)"
      if [[ -n "$hostv" ]]; then _tum_flip_hide "$pane"; else _tum_flip_show "$pane" "$host"; fi
      _tum_result "$pane"; return 0 ;;
    *)
      # multi-match. A2 group detection only for util-level (name) matches.
      local -a matches=("${hits[@]}")
      if [[ "$level" == "util" ]]; then
        local is_group=0 mid lay ns nsval="" mixed=0
        is_group=1
        for mid in "${matches[@]}"; do
          lay="$(_tm display-message -p -t "$mid" '#{#{@tum-layout}}' 2>/dev/null)"
          ns="${lay%%:*}"
          [[ -n "$ns" ]] || { mixed=1; break; }
          [[ -z "$nsval" ]] && nsval="$ns"
          [[ "$nsval" == "$ns" ]] || { mixed=1; break; }
        done
        (( mixed )) && is_group=0
        if (( is_group )) && ! (( ${_TUM_OPT_GROUP:-0} )); then
          # BUG-2: a multi-pane layout without --group -> picker over EVERY pane
          # belonging to that layout (ls-style rows, per PICK-2), so you pick the
          # one you mean. (Previously this errored "use --group".)
          local pick pp
          pick="$(_tum_pick_multi "flip: pick a pane" "${matches[@]}")" || return 1
          [[ -n "$pick" ]] || return 1
          while IFS=$'\n' read -r pp; do
            [[ -n "$pp" ]] || continue
            hostv="$(tum_state_get "$pp" host)"
            [[ -n "$hostv" ]] && _tum_flip_hide "$pp" || _tum_flip_show "$pp" "$host"
            _tum_result "$pp"
          done <<<"$pick"
          return 0
        fi
        if (( ${_TUM_OPT_GROUP:-0} )) || (( is_group )); then
          local pp
          for pp in "${matches[@]}"; do
            hostv="$(tum_state_get "$pp" host)"
            [[ -n "$hostv" ]] && _tum_flip_hide "$pp" || _tum_flip_show "$pp" "$host"
            _tum_result "$pp"
          done
          return 0
        fi
      fi
      # multi-match -> multi-select picker (label = "util (state, slot)")
      local pick pp
      pick="$(_tum_pick_multi "flip: pick a pane" "${matches[@]}")" || return 1
      [[ -n "$pick" ]] || return 1
      while IFS=$'\n' read -r pp; do
        [[ -n "$pp" ]] || continue
        hostv="$(tum_state_get "$pp" host)"
        [[ -n "$hostv" ]] && _tum_flip_hide "$pp" || _tum_flip_show "$pp" "$host"
        _tum_result "$pp"
      done <<<"$pick"
      return 0 ;;
  esac
}
_tum_flip_label() {                       # _tum_flip_label <pane> -> "util (state, slot)" for picker display
  local pane="$1" util state slot host
  util="$(tum_state_get "$pane" util 2>/dev/null)"
  slot="$(tum_state_get "$pane" slot 2>/dev/null)"
  host="$(tum_state_get "$pane" host 2>/dev/null)"
  state="hidden"; [[ -n "$host" ]] && state="shown"
  printf '%s (%s, slot %s)' "${util:-?}" "$state" "${slot:--}"
}

# _tum_picker_rows -> read `key<TAB>field...` lines on stdin, align the field
# columns to each column's max width (space-joined, like _tum_ls_table), and
# write `key<TAB><aligned fields>` on stdout. The key (field 1) is NOT padded, so
# the picker returns a clean pane id. PICK-2: pickers show the same aligned
# columns as `tum ls`.
_tum_picker_rows() {
  awk -F'\t' '
    { n=NF-1; if(n>mx) mx=n; key[NR]=$1; for(i=1;i<=n;i++){ v[NR,i]=$(i+1); if(length($(i+1))>w[i]) w[i]=length($(i+1)) } }
    END {
      for(r=1;r<=NR;r++){
        printf "%s\t", key[r]
        for(i=1;i<=mx;i++){ printf "%-*s", w[i]+0, (v[r,i]==""?"-":v[r,i]); if(i<mx) printf " " }
        printf "\n"
      }
    }
  '
}

_tum_flip_one() {                           # _tum_flip_one [slot] — context-aware or slot toggle (the 0.8 flip)
  local slot="${1:-}"
  if [[ -z "$slot" ]]; then                # context-aware: hide a shown thing, else show a hidden one
    local host pick _tgt
    host="$(tum_current_pane)"
    # PICK-4: at most one picker. Count the panes shown beside the host: when
    # there are >=2, tum_target opens ONE picker and its result (a pick OR a
    # cancel) is final — never fall through to a second (hidden) picker. With
    # 0/1 shown, tum_target returns directly (no picker), so the hidden step
    # below is the first picker.
    local -a shown=()
    local -A _TUM_REC=()
    local line id
    if ! tum_state_has_prefix "$host"; then
      while IFS= read -r line; do
        _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
        [[ -n "${_TUM_REC[util]}" ]] || continue
        [[ "${_TUM_REC[host]}" == "$host" ]] && shown+=("$id")
      done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
    fi
    if (( ${#shown[@]} >= 2 )); then
      _tgt="$(tum_target)"
      if [[ -n "$_tgt" ]] && ! _tum_is_toggle_pane "$_tgt"; then
        _tum_flip_hide "$_tgt" || return 1; _tum_result "$_tgt"; return 0
      fi
      return 1            # cancel or a toggle pane was picked -> stop, no second picker
    fi
    _tgt="$(tum_target)"
    if [[ -n "$_tgt" ]] && ! _tum_is_toggle_pane "$_tgt"; then
      # PICK-5: if we are hiding the focused borrowed pane (you ran flip from
      # inside a utility), put focus back on its host — never strand you on the
      # hidden pane. (When _tgt is a different pane, focus stays on the host.)
      local _fh=""
      [[ "$_tgt" == "$host" ]] && _fh="$(tum_state_get "$_tgt" host 2>/dev/null)"
      _tum_flip_hide "$_tgt" || return 1
      [[ -n "$_fh" ]] && _tm select-pane -t "$_fh" 2>/dev/null
      _tum_result "$_tgt"; return 0
    fi
    # nothing shown -> bring back hidden reusable utilities (multi-select picker)
    local -a hidden=()
    while IFS= read -r pick; do [[ -n "$pick" ]] && hidden+=("$pick"); done < <(_tum_hidden_reusable "$host")
    case "${#hidden[@]}" in
      0) return 1 ;;                       # nothing to flip -> silent (rc 1: no-op, non-zero)
      1) _tum_flip_show "${hidden[0]}" "$host" || return 1; _tum_result "${hidden[0]}"; return 0 ;;
      *) local fp pp
         fp="$(_tum_pick_multi "flip: pick a pane" "${hidden[@]}")" || return 1
         [[ -n "$fp" ]] || return 1
         while IFS= read -r pp; do
           [[ -n "$pp" ]] || continue
           _tum_flip_show "$pp" "$host" 2>/dev/null || continue
           _tum_result "$pp"
         done <<<"$fp"
         return 0 ;;
    esac
  fi
  local host win id line slotv hostv homev pushv layv gslotv p
  local -a gshown=() ghidden=()
  local -A _TUM_REC=()
  host="$(tum_current_pane)"
  win="$(_tm display-message -p -t "$host" '#{window_id}')"
  # 1. a shown managed pane with this slot (ANYWHERE — issue 22: flip <slot> is
  #    global, since slots are globally unique). Pool or owned-by-this-host ->
  #    hide; owned-by-another host is denied.
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    slotv="${_TUM_REC[slot]}"
    [[ "$slotv" == "$slot" ]] || continue
    hostv="${_TUM_REC[host]}"
    [[ -n "$hostv" ]] || continue          # shown only (hidden panes are step 2)
    _tum_is_toggle_pane "$id" && continue
    homev="${_TUM_REC[home]}"
    if [[ -n "$homev" && "$homev" != "$host" ]]; then
      _tum_err "tum flip: slot '$slot' is owned by another host"; return 1
    fi
    _tum_flip_hide "$id"; _tum_result "$id"; return 0
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  # 2. a hidden managed pane with this slot, available to this host -> show
  #    (owned: only its home; pool: any host; pushed panes are not flippable)
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    slotv="${_TUM_REC[slot]}"
    [[ "$slotv" == "$slot" ]] || continue
    hostv="${_TUM_REC[host]}"
    pushv="${_TUM_REC[push]}"
    [[ -z "$hostv" ]] || continue          # hidden only
    [[ -z "$pushv" ]] || continue          # not on the push stack
    _tum_is_toggle_pane "$id" && continue  # toggle panes are managed by `tum toggle`, not flip
    homev="${_TUM_REC[home]}"
    [[ -z "$homev" || "$homev" == "$host" ]] || continue
    _tum_flip_show "$id" "$host"; _tum_result "$id"; return 0
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  # 3. a group slot: members whose lay ends :<slot> and belong to this host ->
  #    group toggle (N8). Any shown -> hide every shown member; all hidden ->
  #    show every hidden member (including any individually-hidden one).
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    layv="${_TUM_REC[layout]}"
    [[ "$layv" == *:* ]] || continue
    gslotv="${layv##*:}"
    [[ "$gslotv" == "$slot" ]] || continue
    hostv="${_TUM_REC[host]}"
    pushv="${_TUM_REC[push]}"
    if [[ "$hostv" == "$host" ]]; then
      gshown+=("$id")
    elif [[ -z "$hostv" && -z "$pushv" ]]; then
      homev="${_TUM_REC[home]}"
      [[ -z "$homev" || "$homev" == "$host" ]] && ghidden+=("$id")
    fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  if [[ ${#gshown[@]} -gt 0 ]]; then
    for p in "${gshown[@]}"; do _tum_flip_hide "$p"; _tum_result "$p"; done
    return 0
  fi
  if [[ ${#ghidden[@]} -gt 0 ]]; then
    for p in "${ghidden[@]}"; do _tum_flip_show "$p" "$host"; _tum_result "$p"; done   # sized joins: no geom fights
    return 0
  fi
  return 1        # nothing bound to this slot -> silent (rc 1; not-found)
}

# ─── swap (phase 3) ───────────────────────────────────────────────────────────
# tum swap <name|slot> [--focus] exchanges the FOCUSED utility with a HIDDEN
# target, preserving the focused pane's place. The focused pane must be a
# managed utility (it gets parked); the target must be a hidden reusable pane
# (it comes back into the focused pane's spot). This is distinct from `flip`,
# which only hides/shows beside the host: swap preserves the outgoing pane's
# geometry and side, so the incoming pane lands in the same spot. The main user
# is the swap-to-shell fallback (park a utility that has no stdin, read in the
# shell that takes its place, swap back).
_tum_swap_target() {                       # _tum_swap_target <name|slot> -> a hidden pane id to swap in (empty + rc1 if none)
  local want="$1" host line id utilv slotv hostv pushv homev
  local -a hidden=()
  local -A _TUM_REC=()
  host="$(tum_current_pane)"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"; [[ -z "$hostv" ]] || continue     # hidden only
    pushv="${_TUM_REC[push]}";   [[ -z "$pushv" ]] || continue   # not on the push stack
    homev="${_TUM_REC[home]}"
    [[ -z "$homev" || "$homev" == "$host" ]] || continue         # pool or owned-by-this-host
    utilv="${_TUM_REC[util]}"; slotv="${_TUM_REC[slot]}"
    # an empty want (0-arg `tum swap`) matches every hidden pane; a single
    # character is tried as a slot first, then as a name; longer = name only.
    if [[ -z "$want" ]]; then hidden+=("$id")
    elif [[ ${#want} -eq 1 && "$slotv" == "$want" ]]; then hidden+=("$id")
    elif [[ "$utilv" == "$want" ]]; then hidden+=("$id"); fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#hidden[@]}" in
    0) return 1 ;;
    1) printf '%s\n' "${hidden[0]}"; return 0 ;;
    *) printf '%s\n' "$(_tum_pick "swap: pick an instance" "${hidden[@]}")"; return 0 ;;
  esac
}
_tum_resolve_shown() {                     # _tum_resolve_shown <name|slot> -> a shown managed pane id (rc1 if none)
  local want="$1" line id utilv slotv hostv
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"; [[ -n "$hostv" ]] || continue   # shown only
    utilv="${_TUM_REC[util]}"; slotv="${_TUM_REC[slot]}"
    if [[ ${#want} -eq 1 && "$slotv" == "$want" ]] || [[ "$utilv" == "$want" ]]; then printf '%s\n' "$id"; return 0; fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  return 1
}




_tum_is_toggle_pane() {                     # _tum_is_toggle_pane <pane> -> 0 if the pane is a toggle-managed side-pane
  # A toggle pane is parked in a per-host tum-toggle-<host> lot, recorded in
  # @tum-session. flip leaves toggle panes alone — `tum toggle` owns their
  # show/hide — so the flip candidate scans skip them.
  local s; s="$(tum_state_get "$1" session 2>/dev/null)"
  [[ "$s" == tum-toggle-* ]]
}
# _tum_cleanup_toggle_sessions — reap tum-toggle-* lots whose host pane is dead.
# One list-panes -a (for live host ids) + one list-sessions; cheap enough for the
# `tum ls` hook (Step 19). A dead host's toggle lot is killed (its orphaned
# toggle utilities die with it). Returns 0 always (best-effort).
_tum_cleanup_toggle_sessions() {
  local sess hostid allhost
  allhost="$(_tm list-panes -a -F '#{pane_id}' 2>/dev/null)"
  while IFS= read -r sess; do
    [[ "$sess" == tum-toggle-* ]] || continue
    hostid="${sess#tum-toggle-}"
    grep -qx "%$hostid" <<<"$allhost" && continue   # host alive -> keep the lot
    _tm kill-session -t "$sess" 2>/dev/null || true
  done < <(_tm list-sessions -F '#{session_name}' 2>/dev/null)
  return 0
}








# tum_plural <n> <singular> <plural> -> the singular form when n==1, else plural.
# Used by "closed N pane(s)" -> "closed 1 pane" / "closed 3 panes".
tum_plural() { local n="$1"; (( n == 1 )) && printf '%s\n' "$2" || printf '%s\n' "$3"; }







# _tum_close_globs <sess> <all> <glob>... — kill every managed pane in session
# <sess> (empty = any) whose full name matches any glob (empty globs = all in
# session). With a single match, or <all>=1 (--all/-a), close directly. With more
# than one match (and not --all), show a multi-select picker first (cancel ->
# nothing closed, rc 1).
_tum_close_globs() {
  local sess="$1" all="$2"; shift 2
  local -a globs=("$@")
  local id line util layout ns name sessv g matched closed=0 hostv
  local -a kills=()
  local -A _TUM_REC=()
  local allhost raw; raw="$(mktemp)"
  allhost="$(_tm list-panes -a -F '#{pane_id}' 2>/dev/null)"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    util="${_TUM_REC[util]}"; layout="${_TUM_REC[layout]}"
    [[ -n "$util" ]] || continue
    if [[ -n "$sess" ]]; then
      sessv="${_TUM_REC[session]}"                 # F3: read from the scan row, not a per-pane tum_state_get
      [[ "$sessv" == "$sess" ]] || continue
    fi
    if [[ ${#globs[@]} -gt 0 ]]; then
      ns="${layout%%:*}"
      [[ -n "$ns" ]] && name="$ns:$util" || name="$util"
      matched=0
      for g in "${globs[@]}"; do _tum_name_matches "$g" "$name" && { matched=1; break; }; done
      [[ $matched -eq 1 ]] || continue
    fi
    kills+=("$id")
    printf '%s\t%s\n' "$id" "$(_tum_ls_row_from_rec "$allhost")" >> "$raw"
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS" 2>/dev/null)
  (( ${#kills[@]} )) || { rm -f "$raw"; _tum_err "tum close: nothing matched"; return 1; }
  # one match, or --all/-a: close directly (no picker).
  if (( ${#kills[@]} == 1 )) || (( all )); then
    local k
    for k in "${kills[@]}"; do _tm_kill "$k"; closed=$((closed+1)); done
    rm -f "$raw"
    _tum_say 'closed %d %s\n' "$closed" "$(tum_plural "$closed" pane panes)"
    return 0
  fi
  # more than one match: multi-select picker (cancel -> nothing closed, rc 1).
  local items out i key preview
  items="$(mktemp)"; out="$(mktemp)"
  _tum_picker_rows < "$raw" > "$items"; rm -f "$raw"
  preview="$(_tum_pane_preview)"
  tum_picker "close: mark panes to close" "$items" "$out" "$preview" --multi \
    || { rm -f "$items" "$out"; return 1; }
  closed=0
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    key="${line%%$'\t'*}"
    [[ -n "$key" ]] && { _tm_kill "$key"; closed=$((closed+1)); }
  done < "$out"
  rm -f "$items" "$out"
  _tum_say 'closed %d %s\n' "$closed" "$(tum_plural "$closed" pane panes)"
}





# ─── adopt (Phase 4) — adopt an existing pane as a utility ───────────────────
# _tum_adopt_window [hide] — adopt the current window's OTHER panes (not the focused
# host) as a managed layout group, so `tum flip <group-slot>` hides/shows them as
# a unit. The focused pane stays unmanaged (the anchor/host). Already-managed
# panes are skipped. Returns the group slot on stdout. With hide=1 (C4 --hide),
# each member is parked hidden after adoption (tum_park, host-independent).
_tum_adopt_window() {
  local hide="${1:-0}" sess="${2:-}"
  local host win gid gslot id slot m state
  local -a members=()
  host="$(tum_current_pane)"
  win="$(_tm display-message -p -t "$host" '#{window_id}')"
  while IFS= read -r id; do
    [[ -z "$id" || "$id" == "$host" ]] && continue
    tum_state_has_prefix "$id" && continue     # F4: direct @tum-util check, no reconstructed-string parse
    members+=("$id")
  done < <(_tm list-panes -t "$win" -F '#{pane_id}')
  [[ ${#members[@]} -gt 0 ]] || { _tum_err "tum adopt --others: no other panes to adopt here"; return 1; }
  gid="winadopt-$$-$RANDOM"
  for m in "${members[@]}"; do
    slot="$(tum_slot_for "$host")"
    tum_state_init "$m" "adopt-$m" "$host" "" "$slot" "" "adopted-window" "" ""
  done
  gslot="$(tum_slot_for "$host")"
  for m in "${members[@]}"; do tum_state_set "$m" layout "$gid:$gslot"; done
  # C4: --hide parks every member hidden (after init+layout so slots/layout are
  # settled first; tum_park is host-independent, same primitive borrow/run use).
  # FEAT-3: --session <name> parks every member into the NAMED lot <name> (like
  # --hide, but a user-named lot) — set each member's @tum-session first so
  # tum_park moves it there instead of the default hidden lot.
  if (( hide )) || [[ -n "$sess" ]]; then
    if [[ -n "$sess" ]]; then
      tum_ensure_session "$sess" || { _tum_err "tum adopt: cannot create session $sess"; return 1; }
      for m in "${members[@]}"; do tum_state_set "$m" session "$sess"; done
    fi
    for m in "${members[@]}"; do tum_park "$m" || true; done
  fi
  _tum_verbose_p && printf 'adopted %d pane(s) as group slot %s\n' "${#members[@]}" "$gslot" >&2
  _tum_result "$gslot"
}



_tum_ls_table() {                          # _tum_ls_table <truncate:0|1> <termw> <hdr...>  (rows on stdin, tab-separated)
  # Dynamic-width table: each column is padded to its own max width (header or
  # value), so a long value like `tum-toggle-<host>` no longer overflows a
  # fixed `%-10s` and shift the next column. When <truncate> is 1 and the total
  # width exceeds <termw>, the widest column is shrunk one char at a time (and
  # its values cut) until it fits. <truncate>=0 keeps full widths (--popup).
  # <termw> is passed in by the caller (cmd_ls reads COLUMNS/tput cols once) so
  # the piped subshell here does not have to re-derive it.
  local truncate="$1" termw="$2"; shift 2
  local -a hdr=("$@")
  local ncols=${#hdr[@]}
  local -a w=() rf=()
  local j f line nrow=0
  for ((j=0; j<ncols; j++)); do w[j]=${#hdr[j]}; done
  while IFS= read -r line; do
    local -a fields=(); IFS=$'\t' read -ra fields <<<"$line"
    for ((j=0; j<ncols; j++)); do
      f="${fields[j]:-}"
      rf[nrow*ncols+j]="$f"
      (( ${#f} > w[j] )) && w[j]=${#f}
    done
    nrow=$((nrow+1))
  done
  local -a cw=("${w[@]}")
  if (( truncate )); then
    local total=0 mi mw
    for ((j=0; j<ncols; j++)); do total=$((total + cw[j])); done
    total=$((total + ncols - 1))            # the spaces between columns
    while (( total > termw )); do
      mi=0; mw=${cw[0]}
      for ((j=1; j<ncols; j++)); do (( cw[j] > mw )) && { mi=$j; mw=${cw[j]}; }; done
      (( cw[mi] > 1 )) || break
      cw[mi]=$((cw[mi] - 1)); total=$((total - 1))
    done
  fi
  local out="" ff r
  for ((j=0; j<ncols; j++)); do
    local h="${hdr[j]:0:cw[j]}"              # truncate header to the column width too
    printf -v ff '%-*s' "${cw[j]}" "$h"
    out+="$ff"; (( j < ncols-1 )) && out+=' '
  done
  printf '%s\n' "$out"
  for ((r=0; r<nrow; r++)); do
    out=""
    for ((j=0; j<ncols; j++)); do
      f="${rf[r*ncols+j]:-}"
      (( ${#f} > cw[j] )) && f="${f:0:cw[j]}"
      printf -v ff '%-*s' "${cw[j]}" "$f"
      out+="$ff"; (( j < ncols-1 )) && out+=' '
    done
    printf '%s\n' "$out"
  done
}
tum_fmt_age() {                            # tum_fmt_age <seconds> -> "3d"/"5h"/"2m"/"9s"
  local s=${1:-0} d=$(( ${1:-0}/86400 )) h=$(( (${1:-0}%86400)/3600 )) m=$(( (${1:-0}%3600)/60 ))
  if   (( d > 0 )); then printf '%dd' "$d"
  elif (( h > 0 )); then printf '%dh' "$h"
  elif (( m > 0 )); then printf '%dm' "$m"
  else                   printf '%ds' "$s"
  fi
}


# _tum_config_autoload — read ~/.config/tum/config into @tum-* once per tmux
# server. Previously the file was read ONLY by `tum config --load`, so every
# file-based key (hidden-session, default-position, verbose, ...) was silently
# ignored at runtime — the runtime fell back to its hardcoded defaults (the
# "hidden-session is derived internally" report). Guarded by @tum-config-loaded
# so it runs once per server, not on every tum() call; `tum config --load`
# re-reads after an edit.
_tum_config_autoload() {
  local cfg loaded mtime
  cfg="$(_tum_config_file)"; [[ -f "$cfg" ]] || return 0
  # @tum-config-loaded stores the file mtime at which we last read it; re-load
  # only when the file changes, so edits take effect without `tum config --load`
  # (and the steady-state cost is one stat + one show-options per tum call).
  mtime="$(stat -c %Y "$cfg" 2>/dev/null || stat -f %m "$cfg" 2>/dev/null || echo 0)"
  loaded="$(_tm show-options -g -v @tum-config-loaded 2>/dev/null || true)"
  [[ "$loaded" == "$mtime" ]] && return 0
  _tum_config_load "$cfg"
  _tm set-option -g @tum-config-loaded "$mtime" 2>/dev/null || true
}
# _tum_default_side — the default create side: @tum-default-position (from the
# config file), else "right". Read lazily at create time so it reflects edits.
_tum_default_side() {
  local v; v="$(_tm show-options -g -v @tum-default-position 2>/dev/null || true)"
  printf '%s\n' "${v:-right}"
}
# The known config keys (issue 19 schema): default + honored/no-op status, derived
# from which @tum-* options the code actually reads. The config file is
# auto-loaded once per server (_tum_config_autoload), so every key below is
# honored from ~/.config/tum/config. (`completion` is not here: shell completion
# is installed by `make install` and sourced from the shell rc — it is not a
# runtime @tum-* toggle.)
_TUM_CFG_ORDER=(popup popup-size picker chooser host-glyph borrowed-glyph default-position hidden-session color common-commands verbose)
_TUM_CFG_DEFAULTS=( "on" "(tpick default)" "(tpick auto)" "(unset: internal)" "(tum default)" "(tum default)" "right" "tum-hidden" "auto" "(all)" "off" )
_TUM_CFG_STATUS=(  "honored" "honored" "honored" "honored" "honored" "honored" "honored" "honored" "honored" "honored" "honored" )






# cmd_restore <file> [--session <name>] — rebuild a window saved by
# `tum save --window`: split-window per the reconstructed tree, stamp each pane's
# recorded @tum-* state. Prints the new session name. Native tree engine
# (lib/tree.sh in Bash, _tree_* subs in bin/tum.pl).


# ─── status / prompt (Phase 6) — glyphs for the status bar and PS1 ────────────
_tum_glyph() {                              # _tum_glyph <@tum-option> <default> -> the glyph
  local opt="$1" def="$2" g
  g="$(_tm show-options -v -g "$opt" 2>/dev/null || true)"
  printf '%s' "${g:-$def}"
}



# ─── popup / bindings (Phase 6) ─────────────────────────────────────────────
