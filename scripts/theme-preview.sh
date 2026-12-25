#!/usr/bin/env bash
# theme-preview.sh <colour> [style] — a sample of a theme, for the picker. It is
# a drawing, not the real tools.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib/themes.sh
. "$ROOT/scripts/lib/themes.sh"

colour="${1:-}"; style="${2:-}"
vars="$(theme_colour_vars "$ROOT" "$colour")" || exit 1
while IFS='=' read -r key value; do printf -v "C_$key" '%s' "$value"; done <<< "$vars"

rgb() { local h="${1#\#}"; printf '%d;%d;%d' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"; }
# t <fg> <bg> <text>
t() {
  local f="C_$1" b="C_$2"
  printf '\033[38;2;%s;48;2;%sm%s\033[0m' "$(rgb "${!f}")" "$(rgb "${!b}")" "$3"
}
nl() { printf '\n'; }
slant() { printf '\356\202\270'; }   # U+E0B8, needs a Nerd Font

shape="${style:-slabs}"
nl; t muted bg " Prompt "; nl
case "$shape" in
  simple)
    t accent2 bg "me@mac "; t accent bg "~/code/dotfiles [master] "; t accent2 bg "❯ "; t text bg "rg alias" ;;
  matrix)
    t accent bg "┌─["; t accent2 bg "me@mac"; t accent bg "]─["; t text bg "~/code/dotfiles"; t accent bg "]─["; t accent2 bg "git:master ±2"; t accent bg "]─["; t muted bg "0x00"; t accent bg "]"; nl
    t accent bg "└──╼ \$ "; t text bg "rg alias" ;;
  *)
    t on_accent accent "▌ ME "; t accent slab "$(slant)"; t accent2 slab " ~/code/dotfiles "; t slab accent2 "$(slant)"; t on_accent accent2 " master ±2 "; t accent2 bg "$(slant)"; nl
    t accent bg "▶▶ "; t text bg "rg alias" ;;
esac
nl; nl; t muted bg " Code "; nl
t muted bg "  1 "; t accent bg "local "; t text bg "name = "; t string bg '"dotfiles"'; nl
t muted bg "  2 "; t accent2 bg "print"; t text bg "(name, "; t number bg "42"; t text bg ")  "; t muted bg "-- comment"; nl
t good bg "  + added  "; t warning bg "~ changed  "; t error bg "- removed"; nl
nl; t muted bg " Search (fzf) "; nl
t accent bg " > "; t text bg "prof"; nl
t accent2 slab "   choose-profile.sh "; nl
t text bg "   scripts/profile.sh "; nl
nl; t muted bg " tmux "; nl
case "$shape" in
  simple) t accent panel " dots "; t muted panel " 1 zsh "; t text panel " 2 nvim "; t muted panel "      21:14 " ;;
  matrix) t accent panel "[SYS::dots] "; t muted panel " ‹1:zsh› "; t accent2 panel " «2:nvim» "; t deco panel " ▂▃▅▇▅▃ "; t accent panel "["; t text panel "21:14"; t accent panel "]" ;;
  *) t on_accent accent "▌ dots "; t accent panel "$(slant)"; t muted panel "  1 zsh  "; t on_accent accent2 " 2 nvim "; t accent2 panel "$(slant)"; t text slab " 21:14 " ;;
esac
nl
if [ -z "$style" ]; then
  nl; t muted bg " Terminal colours "; nl
  for i in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    t bg "color$i" "    "; [ "$i" = 7 ] && nl
  done
  nl
fi
