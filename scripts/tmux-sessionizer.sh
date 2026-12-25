#!/usr/bin/env bash
# ============================================================================
# tmux-sessionizer.sh — fuzzy-pick a tmux session or a zoxide directory and
# switch to it, creating a session named after the directory when needed.
#
# Usage:
#   tmux-sessionizer.sh            pick with fzf, then switch (or attach)
#   tmux-sessionizer.sh <dir>      skip the picker, go straight to <dir>
#   tmux-sessionizer.sh --list     print candidates, one per line (no fzf)
#   tmux-sessionizer.sh --name <dir>   print the session name used for <dir>
# ============================================================================
set -euo pipefail

need() {
  command -v "$1" >/dev/null 2>&1 || { echo "tmux-sessionizer: $1 not found" >&2; exit 1; }
}

# session_name <dir> — tmux treats '.' and ':' as target separators and
# rejects control characters in session names
session_name() {
  local name
  name="$(basename "$1")"
  name="${name//./_}"
  name="${name//:/_}"
  name="${name//[[:cntrl:]]/_}"
  [ "$name" = "/" ] && name="root"
  printf '%s\n' "$name"
}

# list_candidates — "session<TAB>name" lines first, then "dir<TAB>path" lines
list_candidates() {
  { tmux list-sessions -F '#{session_name}' 2>/dev/null || true; } | sed $'s/^/session\t/'
  { zoxide query -l 2>/dev/null || true; } | sed $'s/^/dir\t/'
}

# go <kind> <value> — switch to a session, creating it for a directory
go() {
  local kind="$1" value="$2" name
  if [ "$kind" = "session" ]; then
    name="$value"
  else
    if [ ! -d "$value" ]; then
      echo "tmux-sessionizer: not a directory: $value" >&2
      exit 1
    fi
    name="$(session_name "$value")"
    # new-session format-expands -s and -c ("#D" is a format, "#(cmd)" runs a
    # command), so a directory name must reach it with every '#' doubled.
    # Targets (-t) are not expanded and take the name as it is.
    tmux has-session -t "=$name" 2>/dev/null \
      || tmux new-session -d -s "${name//#/##}" -c "${value//#/##}"
  fi
  if [ -n "${TMUX:-}" ]; then
    tmux switch-client -t "=$name"
  else
    tmux attach-session -t "=$name"
  fi
}

main() {
  local pick
  case "${1:-}" in
    --name)
      session_name "${2:?--name requires a directory}"
      ;;
    --list)
      need tmux; need zoxide
      list_candidates
      ;;
    "")
      need tmux; need zoxide; need fzf
      # Esc in fzf exits non-zero: treat as "do nothing"
      pick="$(list_candidates | fzf --no-multi --prompt='session> ' --tabstop=10)" || exit 0
      [ -n "$pick" ] || exit 0
      go "${pick%%$'\t'*}" "${pick#*$'\t'}"
      ;;
    *)
      need tmux
      go dir "$1"
      ;;
  esac
}

main "$@"
