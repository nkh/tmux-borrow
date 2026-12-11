# lib/cmd/install.sh — the cmd_install command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_install() {                             # cmd_install <file> [--type layout|util] — copy a .layout/.util into the data dir (FEAT-3)
  local type="" file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help install; return $? ;;
      --type) [[ $# -ge 2 ]] || { _tum_err "tum install: --type needs layout|util"; return 2; }; type="$2"; shift 2 ;;
      --type=*) type="${1#--type=}"; shift ;;
      --*) _tum_err "tum install: unknown option: $1"; return 2 ;;
      *) file="$1"; shift ;;
    esac
  done
  [[ -n "$file" ]] || { _tum_err "tum install: usage: tum install <file> [--type layout|util]"; return 2; }
  [[ -f "$file" ]] || { _tum_err "tum install: no such file: $file"; return 1; }
  local base name ext
  base="${file##*/}"; name="${base%.*}"; ext="${base##*.}"
  [[ "$base" == *.* ]] || { _tum_err "tum install: '$file' has no .layout/.util extension (use --type)"; return 2; }
  # auto-detect type from the extension if not given
  if [[ -z "$type" ]]; then
    case "$ext" in
      layout) type=layout ;; util) type=util ;;
      *) _tum_err "tum install: cannot infer --type from '.$ext' (use --type layout|util)"; return 2 ;;
    esac
  fi
  case "$type" in
    layout|util) ;;
    *) _tum_err "tum install: --type must be layout or util (got '$type')"; return 2 ;;
  esac
  local dd sub dest
  dd="$(_tum_datadir)"; sub=$([[ "$type" == layout ]] && echo layouts || echo utils)
  dest="$dd/$sub/$name.$type"
  mkdir -p "$dd/$sub" || { _tum_err "tum install: cannot create '$dd/$sub'"; return 1; }
  cp -f "$file" "$dest" || { _tum_err "tum install: copy failed"; return 1; }
  _tum_result "$dest"
  echo "installed: $name ($type) -> $dest" >&2
}