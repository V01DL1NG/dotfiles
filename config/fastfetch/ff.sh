#!/bin/sh
# Run fastfetch with one piece of art, shrunk to fit this terminal.
#   ff.sh          print once
#   ff.sh --live   redraw on every terminal resize (Ctrl-C quits)
#   ff.sh --help   everything; ff.sh help COMMAND for one command
dir=$(cd "$(dirname "$0")" && pwd)

case "${1:-}" in
  help|-h|--help|check|new|list|use|show|edit|rm) exec python3 "$dir/ffp.py" "$@" ;;
  --live) case "${2:-}" in -h|--help) exec python3 "$dir/ffp.py" help live ;; esac ;;
esac

art="$dir/thoughtful.txt"
conf="$dir/streetpunk.jsonc"
if paths=$(python3 "$dir/ffp.py" paths ${FF_PROFILE:+"$FF_PROFILE"}); then
  art=$(printf '%s\n' "$paths" | sed -n 1p)
  conf=$(printf '%s\n' "$paths" | sed -n 2p)
fi

tmp=$(mktemp "${TMPDIR:-/tmp}/ff-art.XXXXXX") || exit 1
trap 'rm -f "$tmp"' EXIT

draw() {
  size=$( (stty size </dev/tty) 2>/dev/null )
  rows=${size% *}
  cols=${size#* }
  : "${rows:=24}" "${cols:=80}"

  # keep room for the info column, art padding and the prompt
  w=$((cols - 46))
  h=$((rows - 3))
  if python3 "$dir/ffp.py" render "$art" "$w" "$h" >"$tmp"; then
    fastfetch -c "$conf" --logo-type file --logo "$tmp" "$@"
  else
    fastfetch -c "$conf" --logo none "$@"
  fi
}

if [ "$1" = "--live" ]; then
  shift
  trap 'exit 0' INT TERM
  last=
  while :; do
    now=$( (stty size </dev/tty) 2>/dev/null )
    if [ "$now" != "$last" ]; then
      last=$now
      printf '\033[H\033[2J\033[3J'
      draw "$@"
    fi
    sleep 0.3
  done
fi

draw "$@"
