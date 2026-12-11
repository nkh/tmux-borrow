# lib/cmd/complete.sh — the cmd_complete command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

tum_picker() {
  local prompt="$1" items="$2" out="$3" preview="${4:-}" multi="${5:-}" picker sel ch line
  # @tum-chooser (legacy chooser contract) wins if set (tum_chooser errors if
  # it is set but not found).
  ch="$(_tm show-options -v -g @tum-chooser 2>/dev/null || _tm show-options -v -s @tum-chooser 2>/dev/null || true)"
  if [[ -n "$ch" ]]; then tum_chooser "$prompt" "$items" "$out"; return $?; fi
  # Inside a display-popup (TUM_IN_POPUP=1, set by the keymap's display-popup -E
  # bindings for `tum borrow`/`tum borrow --run`/etc., or by `tum run --picker`),
  # the chooser must render INLINE in the popup's TTY — tmux cannot nest a
  # second display-popup, so tpick --popup is
  # out. tpick WITHOUT --popup may exit non-interactively (no TUI), which is the
  # "popup picker does nothing" symptom. tum_chooser's numbered-list + `read` works
  # reliably in the popup's TTY, so prefer it whenever we are already inside one.
  [[ -n "${TUM_IN_POPUP:-}" ]] && { tum_chooser "$prompt" "$items" "$out"; return $?; }
  # tpick: TPICK env, else @tum-picker option, else AUTO-DEFAULT to the `tpick`
  # binary on PATH (issue 18 — install tpick, get popups, zero config). Only
  # when tpick is not configured AND not on PATH (or TUM_NO_TPICK=1 opts out)
  # does the internal numbered-list fallback run. Configured-but-not-found is
  # still an ERROR (no silent fallback).
  picker="${TPICK:-}"
  [[ -n "$picker" ]] || picker="$(_tm show-options -v -g @tum-picker 2>/dev/null || _tm show-options -v -s @tum-picker 2>/dev/null || true)"
  if [[ -z "$picker" ]]; then
    # auto-default: tpick on PATH, zero config. TUM_NO_TPICK=1 opts back out
    # (the test mock and anyone wanting the plain numbered-list fallback).
    if [[ -z "${TUM_NO_TPICK:-}" ]] && command -v tpick >/dev/null 2>&1; then
      picker=tpick                       # auto-default: tpick on PATH, no config needed
    else
      tum_chooser "$prompt" "$items" "$out"   # internal numbered-list fallback
      return $?
    fi
  fi
  if ! command -v "$picker" >/dev/null 2>&1 && ! [[ -x "$picker" ]]; then
    echo "tum: tpick set to '$picker' but not found on PATH" >&2
    return 1
  fi
  {
    local -a args=(--prompt "$prompt")
    [[ -n "$preview" ]] && args+=(--preview "$preview")
    [[ "$multi" == "--multi" ]] && args+=(--multi)
    if _tum_use_popup; then
      args+=(--popup)
      local sz; sz="$(_tum_popup_size)"
      [[ -n "$sz" ]] && args+=(--popup-size "$sz")
    fi
    # Run tpick. When --popup is in play AND fzf is absent, tpick exits 2 with
    # "tpick: --popup requires fzf" — that was the "tum flip / borrow --picker do
    # nothing" root cause: every picker call passed --popup, tpick rejected it,
    # tum got an empty selection and returned 1. So: on exit 2 (bad usage) retry
    # once WITHOUT --popup/--popup-size, letting tpick fall back to its inline
    # numbered-list (stderr visible) or inline fzf. Exit 1 (cancel / no items) is
    # NOT retried — a cancel must stay a cancel.
    local prc
    if [[ " ${args[*]} " == *" --popup "* ]]; then
      sel="$("$picker" "${args[@]}" "$items" 2>/dev/null)"; prc=$?   # hide the "requires fzf" noise
    else
      sel="$("$picker" "${args[@]}" "$items")"; prc=$?              # numbered-list / inline fzf: stderr visible
    fi
    if [[ $prc -eq 2 ]] && [[ " ${args[*]} " == *" --popup "* ]]; then
      # tpick rejected --popup (fzf absent). Rebuild args without --popup/--popup-size.
      local -a rargs=() _skip=0 _a
      for _a in "${args[@]}"; do
        if (( $_skip )); then _skip=0; continue; fi
        [[ "$_a" == "--popup-size" ]] && { _skip=1; continue; }
        [[ "$_a" == "--popup" ]] && continue
        rargs+=("$_a")
      done
      if _tum_use_popup && [[ -n "$(_tm list-clients -F '#{client_name}' 2>/dev/null)" ]]; then
        # fzf absent but the user wanted a popup: float tum's OWN display-popup
        # around the inline picker (tpick numbered-list, or inline fzf if present
        # but fzf-tmux unavailable). The picker's stdout cannot return through a
        # display-popup directly, so it writes the selection to a temp file that
        # tum reads back. This is what makes `tum flip`/`tum borrow --picker`/
        # `tum close` open a real popup on a machine that has tpick but NOT fzf.
        # If display-popup itself fails (no client / nested), fall back to inline.
        local _pout _sz _W _H _pcmd _dprc
        _pout="$(mktemp)"
        _sz="$(_tum_popup_size)"; _W="${_sz%%x*}"; _H="${_sz#*x}"
        # FEAT-2: pass _W/_H as-is — cells (100x40) and percent (80%x60%) both work.
        _pcmd="$(_tum_argv_cmdstr "$picker" "${rargs[@]}" "$items") > $(_tum_argv_cmdstr "$_pout")"
        _tm display-popup -E -w "$_W" -h "$_H" "$_pcmd" 2>/dev/null; _dprc=$?
        if [[ $_dprc -eq 0 ]]; then
          sel="$(cat "$_pout" 2>/dev/null)"              # picker ran; empty = cancel
        else
          sel="$("$picker" "${rargs[@]}" "$items" 2>/dev/null)"   # display-popup failed -> inline
        fi
        rm -f "$_pout"; prc=0
      else
        sel="$("$picker" "${rargs[@]}" "$items")"; prc=$?             # retry: no --popup, stderr visible
      fi
    fi
    # tpick returns whole lines; the key (field 1) is what we consume.
    if [[ -n "$sel" ]]; then
      while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        printf '%s\n' "${line%%$'\t'*}"
      done <<<"$sel" > "$out"
    else
      : > "$out"
    fi
    [[ -s "$out" ]] && return 0
    return 1
  }
}

cmd_complete() {                            # cmd_complete [target...] [--session <name>] — idempotent ensure-visible (0.9.0)
  # Brings the target(s) to shown: hidden ones are shown, missing ones are
  # created (via borrow), shown ones are left alone. Distinct from `borrow`:
  # no rearrangement of already-shown members. `--session <name>` (FEAT-3/#3,
  # position-independent) ensures the named lot exists; a missing target is then
  # created in it (via cmd_borrow, which honors _TUM_OPT_SESSION). `--position`
  # wins for this invocation only.
  local -a targets=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help complete 2>/dev/null || { echo "tum complete: ensure a target is shown (idempotent)" >&2; return 0; } ;;
      --session) [[ $# -ge 2 ]] || { _tum_err "tum complete: --session needs a name"; return 2; }; _tum_valid_name "$2" "session" || return $?; _TUM_OPT_SESSION="$2"; shift 2 ;;
      --position|--side) [[ $# -ge 2 ]] || { _tum_err "tum complete: $1 needs right|left|top|bottom"; return 2; }; _TUM_OPT_POSITION="$2"; shift 2 ;;
      --picker)  shift ;;
      *)         targets+=("$1"); shift ;;
    esac
  done
  if [[ -n "${_TUM_OPT_SESSION:-}" ]]; then
    tum_ensure_session "$_TUM_OPT_SESSION" || { _tum_err "tum complete: cannot create session $_TUM_OPT_SESSION"; return 1; }
    # complete is ensure-visible: a missing target is created BESIDE the host
    # (visible), never hidden in the lot. Clear the override so the cmd_borrow
    # call below does not route the create into the named lot. The lot itself is
    # already ensured above.
    _TUM_OPT_SESSION=""
  fi
  local host; host="$(tum_current_pane)"
  if [[ ${#targets[@]} -eq 0 ]]; then
    # no-arg picker over every on-disk utility
    local items out pick d f name
    items="$(mktemp)"; out="$(mktemp)"
    d="$(tum_defs_dir)"
    for f in "$d"/*.util; do
      [[ -f "$f" ]] || continue
      name="$(basename "$f")"; name="${name%.*}"
      printf '%s\n' "$name" >> "$items"
    done
    if [[ ! -s "$items" ]]; then echo "tum complete: no utilities defined" >&2; rm -f "$items" "$out"; return 1; fi
    tum_picker "complete: pick a utility" "$items" "$out" \
      || { rm -f "$items" "$out"; return 1; }
    pick="$(cat "$out")"; rm -f "$items" "$out"
    [[ -n "$pick" ]] || return 1
    targets+=("$pick")
  fi
  local t pane hostv rc=0
  for t in "${targets[@]}"; do
    pane="$(_tum_target_resolve "$t" 2>/dev/null)"
    if [[ $? -eq 0 && -n "$pane" ]]; then
      hostv="$(tum_state_get "$pane" host 2>/dev/null)"
      if [[ -z "$hostv" ]]; then _tum_flip_show "$pane" "$host" || rc=1; else :; fi   # shown -> no-op
      _tum_result "$pane"
    else
      # not present -> create it (borrow is idempotent on reuse); print the pane
      pane="$(cmd_borrow "$t" 2>/dev/null)"
      [[ -n "$pane" ]] && _tum_result "$pane" || rc=1
    fi
  done
  return $rc
}
