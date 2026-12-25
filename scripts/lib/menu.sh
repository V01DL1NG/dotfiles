# shellcheck shell=bash
# menu.sh — pick one of a few choices: fzf in a terminal, else a numbered list.
# Bash 3.2 is enough.
#
#   menu_pick [-d N] "Question" "first" "second" ...
#
# Sets MENU_CHOICE to the number (from 1) of the choice. Fails when nothing was
# chosen (Esc, or the input ended); the caller then keeps its default.
# -d N says which choice is the default: fzf starts on it.

MENU_CHOICE=""

_menu_has_fzf() { [ -t 0 ] && [ -t 2 ] && command -v fzf >/dev/null 2>&1; }

menu_pick() {
  local default=1
  if [ "$1" = -d ]; then default="$2"; shift 2; fi
  local question="$1"; shift
  local options=("$@") i line answer
  MENU_CHOICE=""

  if _menu_has_fzf; then
    line="$({
        printf '%s\t%s\n' "$default" "${options[$((default - 1))]}"
        for ((i = 1; i <= ${#options[@]}; i++)); do
          [ "$i" -eq "$default" ] || printf '%s\t%s\n' "$i" "${options[$((i - 1))]}"
        done
      } | fzf --delimiter='\t' --with-nth=2.. --no-multi --reverse --height=~40% \
              --prompt "$question > " --header "Enter to choose · Esc to leave it")" || return 1
    MENU_CHOICE="${line%%$'\t'*}"
    return 0
  fi

  echo "  $question" >&2
  for ((i = 1; i <= ${#options[@]}; i++)); do
    echo "  $i) ${options[$((i - 1))]}" >&2
  done
  while :; do
    printf '  Choose 1-%s: ' "${#options[@]}" >&2
    read -r answer || { echo >&2; return 1; }
    case "$answer" in ''|*[!0-9]*) ;; *)
      if [ "$answer" -ge 1 ] && [ "$answer" -le "${#options[@]}" ]; then
        MENU_CHOICE="$answer"; return 0
      fi ;;
    esac
    echo "  Enter a number from 1 to ${#options[@]}." >&2
  done
}
