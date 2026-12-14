# lib/cmd/bindings.sh — the cmd_bindings command (#51). Sourced by bin/tum
# after lib/core.sh.
#
# Two views (issue: suggested vs. registered):
#   tum bindings             — LIVE: what is really registered on this server
#                              (tmux list-keys), so what you can press NOW.
#   tum bindings --reference — the project's SUGGESTED keymap (shipped
#                              tum-bindings.tsv/.conf), kept as a reference.
# The two differ on purpose: the suggested map is big and complete; the user
# picks a subset or their own keys via scripts/tum-register-bindings
# (take defaults / copy & edit / register your own file / unregister). `tum
# bindings` never runs anything — both views are read-only.

_tum_popup_size() {                         # -> WxH[%] from --popup-size / TUM_POPUP_SIZE / @tum-popup-size, else default 80%x60%
  # FEAT-2: accepts both cells (100x40) and percent (80%x60%). The default is
  # percent (80%x60%) so the popup scales with the window; a cell size is used
  # verbatim. tmux display-popup accepts both forms, so callers pass W/H as-is.
  local sz="${_TUM_OPT_POPUP_SIZE:-${TUM_POPUP_SIZE:-}}"
  [[ -n "$sz" ]] || sz="$(_tm show-options -v -g @tum-popup-size 2>/dev/null || true)"
  [[ -n "$sz" ]] || sz="80%x60%"            # default 80% x 60% (width x height)
  printf '%s\n' "$sz"
}

# _tum_bindings_tsv — locate the shipped TSV (descriptions for the suggested
# keymap; also the anchors the live view matches against).
_tum_bindings_tsv() {
  local cand
  for cand in "${TUM_DATA_DIR:-}" "$_TUM_ROOT/share/tum" "$_TUM_ROOT/scripts"; do
    [[ -n "$cand" && -f "$cand/tum-bindings.tsv" ]] && { printf '%s\n' "$cand/tum-bindings.tsv"; return 0; }
  done
  return 1
}

# _tum_bindings_ref_body <tsv> — the suggested keymap, rendered from the TSV.
# Same shape as the live view (description first, command second, grouped by
# entry path) so the two are visually comparable.
_tum_bindings_ref_body() {
  local tsv="$1"
  awk -F'\t' '
    BEGIN {
      title["prefix"]="Entry: <prefix> <key>            (direct bindings)"
      title["tum-root"]="After <prefix> t:             (the tum-root table)"
      title["tum-flip"]="After <prefix> H:             (the flip-flop slot table)"
      title["tum-layout"]="After <prefix> t l:          (the layout family)"
      title["tum-go"]="After <prefix> t g:             (the go/view family)"
      title["tum-config"]="After <prefix> t c:          (the config family)"
      order[n++]="prefix"; order[n++]="tum-root"; order[n++]="tum-flip"
      order[n++]="tum-layout"; order[n++]="tum-go"; order[n++]="tum-config"
      printf "tum-borrow key bindings — the SUGGESTED keymap (a project reference)\n\n"
      printf "Nothing here is registered until you make it so (see the footer).\n"
      printf "tum bindings (no flag) shows what is really registered now.\n"
    }
    /^#/ || NF<3 { next }                    # comment lines / malformed rows
    {
      tbl=$1; key=$2; desc=$3; cmd=$4
      # the TSV stores the command without the leading `tum`; `-` = a pure
      # table-switch (nothing runs) — show nothing for those
      rows[tbl] = rows[tbl] sprintf("  %-9s %-47s %s\n", key, desc, (cmd=="-"?"":"tum " cmd))
      seen[tbl]=1
    }
    END {
      for (i=0; i<n; i++) {
        t=order[i]
        if (t in seen) { printf "\n%s\n\n", title[t]; printf "%s", rows[t] }
      }
      printf "\nTake all:   tum-register-bindings --defaults\n"
      printf "Or pick:     tum-register-bindings      (copy & edit / own file / unregister)\n"
      printf "This listing is read-only: it never runs a binding.\n"
    }
  ' "$tsv"
}

# _tum_bindings_live_body <tsv> — what is really registered on THIS server,
# from `tmux list-keys` (tables: prefix/root entry keys + the tum-* tables).
# Descriptions come from the TSV when the registered binding matches a
# suggested (table, key, command); anything else the user registered is
# shown with its own action. Read-only.
_tum_bindings_live_body() {
  local tsv="$1" tmp_keys
  tmp_keys="$(mktemp)"
  # collect the live keys: tum tables in full, plus tum's prefix entries
  {
    local t
    for t in tum-root tum-flip tum-layout tum-go tum-config; do
      _tm list-keys -T "$t" 2>/dev/null
    done
    # prefix: only bindings whose command actually runs tum (word boundary —
    # tmux's own `prefix t` = clock-mode must not be counted as a tum binding)
    _tm list-keys -T prefix 2>/dev/null | awk '$0 ~ /(^|[^A-Za-z0-9_])tum([^A-Za-z0-9_]|$)/'
  } > "$tmp_keys"
  # render: TSV rows that match live bindings keep their description; live
  # bindings with no TSV row are appended with their actual action.
  awk -F'\t' -v keys="$tmp_keys" '
    BEGIN {
      title["prefix"]="Entry: <prefix> <key>            (direct bindings)"
      title["tum-root"]="After <prefix> t:             (the tum-root table)"
      title["tum-flip"]="After <prefix> H:             (the flip-flop slot table)"
      title["tum-layout"]="After <prefix> t l:          (the layout family)"
      title["tum-go"]="After <prefix> t g:             (the go/view family)"
      title["tum-config"]="After <prefix> t c:          (the config family)"
      order[n++]="prefix"; order[n++]="tum-root"; order[n++]="tum-flip"
      order[n++]="tum-layout"; order[n++]="tum-go"; order[n++]="tum-config"
      while ((getline line < keys) > 0) {
        # bind-key -T <table> <key> <command...>  (tmux pads columns with
        # spaces, so re-split the head on whitespace, then cut the tail)
        if (line ~ /^bind-key[ \t]+-T[ \t]+/) {
          tbl = line; sub(/^bind-key[ \t]+-T[ \t]+/, "", tbl); sub(/[ \t].*$/, "", tbl)
          key = line; sub(/^bind-key[ \t]+-T[ \t]+[^ \t]+[ \t]+/, "", key); sub(/[ \t].*$/, "", key)
          cmd = line; sub(/^bind-key[ \t]+-T[ \t]+[^ \t]+[ \t]+[^ \t]+[ \t]+/, "", cmd)
          ltab[tbl]=1; lkey[tbl SUBSEP key]=1; lcmd[tbl SUBSEP key]=cmd
        }
      }
      close(keys)
      printf "tum-borrow key bindings — REGISTERED on this server (live)\n\n"
    }
    /^#/ || NF<3 { next }
    {
      tbl=$1; key=$2; desc=$3; cmd=$4
      if (tbl=="tum-flip" && key=="0-9/a-z") {
        # the TSV compresses 36 slot keys into one row; they all match live
        matched=0
        for (k = lnum; k in lkey; k++) { }   # no-op; slots handled below
        for (s in lkey) {
          split(s, sk, SUBSEP)
          if (sk[1]=="tum-flip") matched=1
        }
        if (matched) {
          rows[tbl] = rows[tbl] sprintf("  %-9s %-47s %s\n", key, desc, (cmd=="-"?"":"tum " cmd))
          seen[tbl]=1
          for (s in lkey) { split(s, sk, SUBSEP)
            if (sk[1]=="tum-flip") used[s]=1 }
          next
        }
      }
      if ((tbl SUBSEP key) in lkey) {
        rows[tbl] = rows[tbl] sprintf("  %-9s %-47s %s\n", key, desc, (cmd=="-"?"":"tum " cmd))
        seen[tbl]=1; used[tbl SUBSEP key]=1
      }
    }
    END {
      for (i=0; i<n; i++) {
        t=order[i]
        if (t in seen) { printf "\n%s\n\n", title[t]; printf "%s", rows[t] }
      }
      # anything registered that the TSV does not describe (user additions,
      # rekeyed defaults) — shown with its own action, clearly marked
      extra=0
      for (s in lkey) {
        if (!(s in used)) {
          split(s, sk, SUBSEP)
          ekey[sk[1]] = ekey[sk[1]] sprintf("  %-9s %-47s %s\n", sk[2], "(registered; not in the suggested keymap)", lcmd[s])
          eseen[sk[1]]=1; extra++
        }
      }
      if (extra) {
        printf "\nRegistered on this server but not in the suggested keymap:\n\n"
        for (i=0; i<n; i++) if (order[i] in eseen) printf "%s", ekey[order[i]]
      }
      nreg=0; for (s in lkey) nreg++
      printf "\n%d binding(s) registered. Suggested keymap: tum bindings --reference\n", nreg
      printf "Register / unregister: tum-register-bindings   Read-only: this runs nothing.\n"
    }
  ' "$tsv"
  rm -f "$tmp_keys"
}

cmd_bindings() {                          # cmd_bindings [--reference] [--popup|-p] — live registered bindings (default) or the suggested keymap (--reference)
  # Default: LIVE — every tum binding actually registered on this server, from
  # `tmux list-keys`. --reference: the project's suggested keymap (the shipped
  # TSV/.conf), which is big on purpose — take it as-is, copy & edit it, or
  # register your own file via tum-register-bindings. --popup/-p wraps either
  # view in a read-only display-popup. Read-only in both views; --list is a
  # deprecated alias for the default, kept for back-compat.
  local popup=0 reference=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help bindings; return $? ;;
      --popup|-p) popup=1; shift ;;
      --reference|-r) reference=1; shift ;;
      --list) shift ;;   # deprecated alias for the default (live stdout listing)
      *) _tum_err "tum bindings: unknown option: $1"; return 2 ;;
    esac
  done
  local conf="" tsv="" cand body
  for cand in "${TUM_DATA_DIR:-}" "$_TUM_ROOT/share/tum" "$_TUM_ROOT/scripts"; do
    [[ -n "$cand" && -z "$tsv" && -f "$cand/tum-bindings.tsv" ]] && tsv="$cand/tum-bindings.tsv"
    [[ -n "$cand" && -z "$conf" && -f "$cand/tum-bindings.conf" ]] && conf="$cand/tum-bindings.conf"
  done
  if (( reference )); then
    # the suggested keymap: TSV when present, else a mechanical .conf parse
    if [[ -n "$tsv" ]]; then
      body="$(_tum_bindings_ref_body "$tsv")"
    elif [[ -n "$conf" ]]; then
      body="$(printf 'tum-borrow key bindings — SUGGESTED (from %s):\n\n' "$conf"
        awk '
          /^bind-key -T[[:space:]]/ {
            tbl=$3; key=$4
            if (match($0, /tum [a-z]+/)) summ=substr($0, RSTART, RLENGTH)
            else if (match($0, /switch-client -T [a-z-]+/)) summ=substr($0, RSTART, RLENGTH)
            else summ="(shell)"
            printf "  %-10s %-7s %s\n", tbl, key, summ
          }
        ' "$conf")"
    else
      _tum_err "tum bindings: tum-bindings.tsv not found"; return 1
    fi
  else
    # live view. No TSV -> render from list-keys alone (descriptions absent).
    if [[ -n "$tsv" ]]; then
      body="$(_tum_bindings_live_body "$tsv")"
    else
      local t empty=1
      body="tum-borrow key bindings — REGISTERED on this server (live)\n\n"
      for t in tum-root tum-flip tum-layout tum-go tum-config; do
        while IFS= read -r line; do
          [[ -z "$line" ]] && continue
          [[ "$line" == bind-key* ]] || line="bind-key $line"
          printf -v body '%s%s\n' "$body" "$line"
          empty=0
        done < <(_tm list-keys -T "$t" 2>/dev/null)
      done
      if (( empty )); then
        body+="\nNothing registered on this server.\n"
        body+="Register the suggested keymap (all of it, a copy, or your own file):\n"
        body+="  tum-register-bindings            # menu: take defaults / copy & edit / own file\n"
      fi
    fi
  fi
  if (( popup )); then
    # read-only reminder popup; press Enter to close. Never runs a binding.
    local tmp sz W H rc
    tmp="$(mktemp)"; printf '%b\n' "$body" > "$tmp"
    sz="$(_tum_popup_size)"; W="${sz%%x*}"; H="${sz#*x}"
    # FEAT-2: pass W/H as-is — cells (100x40) and percent (80%x60%) both work.
    _tm display-popup -E -w "$W" -h "$H" "less -eXR '$tmp' 2>/dev/null || { cat '$tmp'; printf '\\nPress Enter to close: '; read -r; }" 2>/dev/null
    rc=$?; rm -f "$tmp"
    # headless (no client) or popup unavailable -> fall back to stdout so the
    # list still shows. Never an error.
    (( rc )) && { printf '%b\n' "$body"; return 0; }
    return 0
  fi
  printf '%b\n' "$body"
}
