# lib/tree.sh — the V2 nested-tree reconstruction + replay engine for tum (#51).
#
# Native bash replacement for the former scripts/tum-tree.py. Used by
# cmd_save --window (lib/cmd/save.sh) and cmd_restore (lib/cmd/restore.sh). No
# Python in the runtime path. The algorithm is the guillotine partition
# reconstruction proven by scripts/nested-tree-v2-fuzz.py: a tmux pane layout is
# a guillotine partition, so the final rectangles can be re-bisected recursively
# (find a full-length cut at a pane edge that separates the panes into two
# non-empty groups; split there and recurse).
#
# Sourced by bin/tum after lib/core.sh (uses _tm, tum_state_set, _tum_err, and
# the _TUM_STATE_FIELDS array). Defining these functions runs nothing.
#
# Snapshot format (valid JSON, identical shape the python engine emitted so
# t/steps/86-save-window.sh's `json.load` + 'tree'/'panes' presence check holds):
#   {"window": "<id>", "tree": "<flat>", "panes": ["<tsv-line>", ...]}
# <flat>   = L<idx>                            # leaf
#           | H<x>(<flat>,<flat>)              # horizontal split at edge x (left,right)
#           | V<y>(<flat>,<flat>)              # vertical split at edge y (top,bot)
#           | B<idx,idx,...>                   # bag fallback (not a clean guillotine)
# <tsv-line> = idx \t pane \t l \t t \t r \t b \t <11 @tum-* fields> \t live_command \t cwd

# ─── reconstruct ─────────────────────────────────────────────────────────────
# _tum_tree_rects_to_tree — read "i l t r b" lines on stdin, echo the flat tree.
_tum_tree_rects_to_tree() {
  local -a rs=()
  local line
  while IFS= read -r line; do [[ -n "$line" ]] && rs+=("$line"); done
  local n=${#rs[@]}
  (( n == 0 )) && return 1
  if (( n == 1 )); then printf 'L%s\n' "${rs[0]%% *}"; return 0; fi
  # bounding box
  local L=1000000 T=1000000 R=0 B=0 i l t r b
  for line in "${rs[@]}"; do
    read -r i l t r b <<<"$line"
    (( l < L )) && L=$l; (( t < T )) && T=$t; (( r > R )) && R=$r; (( b > B )) && B=$b
  done
  # vertical cut (a full-height edge x in (L,R)) -> H node (left | right)
  local x y cut dir
  for x in $(printf '%s\n' "${rs[@]}" | awk '{print $2; print $4}' | sort -un); do
    (( x <= L || x >= R )) && continue
    local ok=1 hl=0 hr=0
    for line in "${rs[@]}"; do
      read -r i l t r b <<<"$line"
      if   (( r <= x )); then hl=1
      elif (( l >= x )); then hr=1
      else ok=0; break; fi
    done
    if (( ok && hl && hr )); then
      local -a left=() right=()
      for line in "${rs[@]}"; do
        read -r i l t r b <<<"$line"
        if (( r <= x )); then left+=("$line"); else right+=("$line"); fi
      done
      local lt rt
      lt="$(printf '%s\n' "${left[@]}"  | _tum_tree_rects_to_tree)"
      rt="$(printf '%s\n' "${right[@]}" | _tum_tree_rects_to_tree)"
      printf 'H%d(%s,%s)\n' "$x" "$lt" "$rt"
      return 0
    fi
  done
  # horizontal cut (a full-width edge y in (T,B)) -> V node (top / bot)
  for y in $(printf '%s\n' "${rs[@]}" | awk '{print $3; print $5}' | sort -un); do
    (( y <= T || y >= B )) && continue
    local ok=1 ht=0 hb=0
    for line in "${rs[@]}"; do
      read -r i l t r b <<<"$line"
      if   (( b <= y )); then ht=1
      elif (( t >= y )); then hb=1
      else ok=0; break; fi
    done
    if (( ok && ht && hb )); then
      local -a top=() bot=()
      for line in "${rs[@]}"; do
        read -r i l t r b <<<"$line"
        if (( b <= y )); then top+=("$line"); else bot+=("$line"); fi
      done
      local tt bt
      tt="$(printf '%s\n' "${top[@]}" | _tum_tree_rects_to_tree)"
      bt="$(printf '%s\n' "${bot[@]}"  | _tum_tree_rects_to_tree)"
      printf 'V%d(%s,%s)\n' "$y" "$tt" "$bt"
      return 0
    fi
  done
  # bag fallback (not a clean guillotine): only the first leaf is placeable
  local bag="" idx
  for line in "${rs[@]}"; do idx="${line%% *}"; bag+="${bag:+,}$idx"; done
  printf 'B%s\n' "$bag"
}

# _tum_tree_json_escape <string> -> JSON-safe string (escapes \ " and tab).
_tum_tree_json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

# _tum_tree_reconstruct <window> -> emit the snapshot JSON to stdout.
_tum_tree_reconstruct() {
  local win="$1" win_id
  win_id="$(_tm display-message -p -t "$win" '#{window_id}' 2>/dev/null)"
  [[ -n "$win_id" ]] || win_id="$win"
  local fmt=$'#{pane_id}\t#{pane_left}\t#{pane_top}\t#{pane_right}\t#{pane_bottom}'
  local f
  for f in "${_TUM_STATE_FIELDS[@]}"; do fmt+=$'\t''#{@tum-'"$f"'}'; done
  local -a rows=()
  local line
  while IFS= read -r line; do [[ -n "$line" ]] && rows+=("$line"); done \
    < <(_tm list-panes -t "$win" -F "$fmt" 2>/dev/null)
  local n=${#rows[@]}
  (( n )) || { _tum_err "tum save: no panes in window"; return 1; }
  # flat tree
  local -a rects=()
  local i parts
  for ((i=0; i<n; i++)); do
    IFS=$'\t' read -ra parts <<<"${rows[i]}"
    rects+=("$i ${parts[1]} ${parts[2]} ${parts[3]} ${parts[4]}")
  done
  local tree
  tree="$(printf '%s\n' "${rects[@]}" | _tum_tree_rects_to_tree)"
  # panes: per-record TSV line, JSON-escaped
  local pane live cwd rec esc
  printf '{"window": "%s", "tree": "%s", "panes": [\n' "$win_id" "$tree"
  for ((i=0; i<n; i++)); do
    pane="${rows[i]%%$'\t'*}"   # first tab-field is the pane id
    live="$(_tm display-message -p -t "$pane" '#{pane_current_command}' 2>/dev/null)"
    cwd="$(_tm display-message -p -t "$pane" '#{pane_current_path}' 2>/dev/null)"
    # rec = idx \t <raw row: pane \t l \t t \t r \t b \t <state fields in
    # _TUM_STATE_FIELDS order>> \t live_command \t cwd
    rec="$i"$'\t'"${rows[i]}"$'\t'"$live"$'\t'"$cwd"
    esc="$(_tum_tree_json_escape "$rec")"
    (( i < n-1 )) && printf '"%s",\n' "$esc" || printf '"%s"\n' "$esc"
  done
  printf ']}\n'
}

# _tum_tree_split_tab <string> -> _TUM_SPLIT[] array, splitting on real tabs and
# PRESERVING empty fields (bash `read -ra` collapses consecutive delimiters,
# which would misalign unset @tum-* fields).
_tum_tree_split_tab() {
  _TUM_SPLIT=()
  local rest="$1" part
  while [[ "$rest" == *$'\t'* ]]; do
    part="${rest%%$'\t'*}"; _TUM_SPLIT+=("$part"); rest="${rest#*$'\t'}"
  done
  _TUM_SPLIT+=("$rest")
}

# ─── replay ──────────────────────────────────────────────────────────────────
# _tum_tree_replay_node <anchor-pane-id> — recursively build the tree (in the
# globals _TT tree string + _TI index) inside <anchor>; fills _TUM_LEAVES
# (idx -> new pane id).
_tum_tree_replay_node() {
  local anchor="$1" c
  c="${_TT:_TI:1}"
  case "$c" in
    L)
      _TI=$((_TI+1)); local idx=""
      while [[ "${_TT:_TI:1}" =~ [0-9] ]]; do idx+="${_TT:_TI:1}"; _TI=$((_TI+1)); done
      _TUM_LEAVES[$idx]="$anchor"
      ;;
    H|V)
      _TI=$((_TI+1)); local cut=""
      while [[ "${_TT:_TI:1}" =~ [0-9] ]]; do cut+="${_TT:_TI:1}"; _TI=$((_TI+1)); done
      [[ "${_TT:_TI:1}" == "(" ]] && _TI=$((_TI+1))
      local rect l t r b span size newp dir
      rect="$(_tm display-message -p -t "$anchor" '#{pane_left} #{pane_top} #{pane_right} #{pane_bottom}' 2>/dev/null)"
      read -r l t r b <<<"$rect"
      if [[ "$c" == H ]]; then
        span=$((r-l)); (( span <= 0 )) && span=1
        size=$(( (r-cut)*100/span )); (( size < 1 )) && size=1; (( size > 99 )) && size=99
        dir=-h
      else
        span=$((b-t)); (( span <= 0 )) && span=1
        size=$(( (b-cut)*100/span )); (( size < 1 )) && size=1; (( size > 99 )) && size=99
        dir=-v
      fi
      newp="$(_tm split-window "$dir" -l "${size}%" -P -F '#{pane_id}' -d -t "$anchor" 2>/dev/null)"
      _tum_tree_replay_node "$anchor"                  # left / top child stays in anchor
      [[ "${_TT:_TI:1}" == "," ]] && _TI=$((_TI+1))    # consume the separator
      _tum_tree_replay_node "$newp"                    # right / bot child is the new pane
      [[ "${_TT:_TI:1}" == ")" ]] && _TI=$((_TI+1))    # close this node
      ;;
    B)
      _TI=$((_TI+1)); local idx=""
      while [[ "${_TT:_TI:1}" =~ [0-9,] ]]; do idx+="${_TT:_TI:1}"; _TI=$((_TI+1)); done
      _TUM_LEAVES["${idx%%,*}"]="$anchor"
      ;;
  esac
}

# _tum_tree_replay <file> [session] — rebuild the saved tree in a fresh session,
# stamp each leaf's recorded @tum-* state; print the new session name.
_tum_tree_replay() {
  local file="$1" session="${2:-}"
  [[ -f "$file" ]] || { _tum_err "tum restore: no such file: $file"; return 1; }
  local content tree
  content="$(cat "$file")"
  tree="$(printf '%s' "$content" | sed -n 's/.*"tree": "\([^"]*\)".*/\1/p')"
  [[ -n "$tree" ]] || { _tum_err "tum restore: snapshot has no tree"; return 1; }
  local hsess anchor
  hsess="${session:-tum-restore-$$}"
  anchor="$(_tm new-session -d -s "$hsess" -x 120 -y 40 -P -F '#{pane_id}' 2>/dev/null)"
  [[ -n "$anchor" ]] || { _tum_err "tum restore: cannot create session $hsess"; return 1; }
  declare -gA _TUM_LEAVES=()
  _TT="$tree"; _TI=0
  _tum_tree_replay_node "$anchor"
  # parse + stamp each pane record. rec layout: idx(0) pane(1) l(2) t(3) r(4) b(5)
  # <state fields in _TUM_STATE_FIELDS order>(6..) live cwd. Split on real tabs,
  # preserving empty fields (unset @tum-* options).
  local raw idx pid fi v field
  while IFS= read -r raw; do
    [[ -n "$raw" ]] || continue
    raw="${raw#\"}"; raw="${raw%\"}"          # strip JSON quotes
    raw="${raw//\\t/$'\t'}"                    # unescape tabs
    _tum_tree_split_tab "$raw"
    idx="${_TUM_SPLIT[0]}"
    pid="${_TUM_LEAVES[$idx]:-}"
    [[ -n "$pid" ]] || continue
    for ((fi=0; fi<${#_TUM_STATE_FIELDS[@]}; fi++)); do
      field="${_TUM_STATE_FIELDS[fi]}"
      v="${_TUM_SPLIT[6+fi]:-}"
      # a shown pane rebinds to the new host (empty host -> anchor)
      [[ "$field" == host && -z "$v" ]] && v="$anchor"
      [[ -n "$v" ]] && tum_state_set "$pid" "$field" "$v"
    done
  done < <(printf '%s' "$content" | grep -oE '"[0-9]+\\t[^"]*"')
  _tm select-pane -t "$anchor" 2>/dev/null || true
  printf '%s\n' "$hsess"
}
