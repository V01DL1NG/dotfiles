# shellcheck shell=bash
# scripts/lib/theme-picker.sh — pick a colour set and a style. Source after
# themes.sh. Must work on bash 3.2.

# _picker_rows <root> <colour|style> <current> — "name<TAB>label", current first
_picker_rows() {
  local root="$1" what="$2" current="$3" name file label
  { [ -z "$current" ] || echo "$current"; "theme_${what}_list" "$root" | grep -vx -- "$current"; } |
  while IFS= read -r name; do
    if [ "$what" = colour ]; then file="$root/themes/colours/$name.conf"
    else file="$root/themes/styles/$name/style.conf"; fi
    [ -f "$file" ] || continue
    label="$(theme_get "$file" title) — $(theme_get "$file" description)"
    [ "$name" = "$current" ] && label="$label (current)"
    printf '%s\t%s\n' "$name" "$label"
  done
}

# _picker_fzf <title> <preview command> — rows on stdin, the picked name out
_picker_fzf() {
  local picked
  # the installed theme's own fzf options must not restyle the picker
  picked="$(FZF_DEFAULT_OPTS='' FZF_DEFAULT_OPTS_FILE='' SHELL="$(command -v bash)" fzf \
    --height=100% --layout=reverse --border --no-multi --delimiter=$'\t' --with-nth=2 \
    --header="Pick the $1 · Enter selects · Esc goes back" --prompt="$1> " \
    --preview="$2" --preview-window=right,65%)" || return 130
  printf '%s\n' "${picked%%$'\t'*}"
}

# _picker_menu <title> — rows on stdin, the picked name out; q cancels
_picker_menu() {
  local rows=() row i=1 choice
  while IFS= read -r row; do rows+=("$row"); done
  printf '\n  Pick the %s:\n\n' "$1" >&2
  for row in "${rows[@]}"; do printf '  %d) %s\n' "$i" "${row#*$'\t'}" >&2; i=$((i + 1)); done
  printf '  q) Quit\n\n' >&2
  while true; do
    printf '  Choose [1-%d]: ' "${#rows[@]}" >&2
    IFS= read -r choice <&3 || return 130
    case "$choice" in q|Q) return 130 ;; esac
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#rows[@]} )); then
      printf '%s\n' "${rows[$((choice - 1))]%%$'\t'*}"
      return 0
    fi
    echo "  Enter a number between 1 and ${#rows[@]}, or q." >&2
  done
}

# pick_theme <root> [current colour] [current style] — sets PICKED_COLOUR and
# PICKED_STYLE; returns 130 if cancelled. DOTFILES_PICKER=menu skips fzf.
pick_theme() {
  local root="$1" preview rows
  exec 3<&0
  if [ "${DOTFILES_PICKER:-}" = menu ] || ! command -v fzf >/dev/null 2>&1; then
    rows="$(_picker_rows "$root" colour "${2:-}")"
    PICKED_COLOUR="$(_picker_menu colours <<< "$rows")" || return 130
    rows="$(_picker_rows "$root" style "${3:-}")"
    PICKED_STYLE="$(_picker_menu style <<< "$rows")" || return 130
    return 0
  fi
  preview="bash $(printf '%q' "$root/scripts/theme-preview.sh")"
  while true; do
    PICKED_COLOUR="$(_picker_rows "$root" colour "${2:-}" | _picker_fzf colours "$preview {1}")" || return 130
    # Esc here goes back to the colours
    PICKED_STYLE="$(_picker_rows "$root" style "${3:-}" | _picker_fzf style "$preview $PICKED_COLOUR {1}")" && return 0
  done
}
