#!/usr/bin/env bash
# sp.sh — Spotify from the shell. The commands live in mmm ("mmm sp"); this adds
# the two that need the dotfiles: "find" (sp-find.sh) and "dash" (opens mmm).
# Bash 3.2 is enough.
set -uo pipefail

die() { echo "sp: $1" >&2; exit 1; }

MMM="$(command -v mmm 2>/dev/null || true)"
[ -n "$MMM" ] || { [ -x "$HOME/.local/bin/mmm" ] && MMM="$HOME/.local/bin/mmm"; }
[ -n "$MMM" ] || die "mmm is not installed (in your dotfiles: ./update.sh add player)"

cmd="${1:-status}"
case "$cmd" in
  find) shift; exec bash "$(dirname "$0")/sp-find.sh" "$@" ;;
  dash) shift; exec "$MMM" "$@" ;;
  help|-h|--help)
    "$MMM" sp help || exit $?
    printf '  find [words]           search your library or all of Spotify, then play\n'
    printf '  dash                   open the media player, mmm\n' ;;
  *) exec "$MMM" sp "$@" ;;
esac
