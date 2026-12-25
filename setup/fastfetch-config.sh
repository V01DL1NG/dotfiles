#!/usr/bin/env bash
# fastfetch-config.sh — set up `ff`: fastfetch in Street Punk, with art that
# shrinks to fit the terminal. Safe to run again.
#
# Usage:
#   ./setup/fastfetch-config.sh            # install and add the ff alias
#   ./setup/fastfetch-config.sh --status   # show what is set up, change nothing
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=scripts/lib/platform.sh
. "$REPO_ROOT/scripts/lib/platform.sh"

FF="$REPO_ROOT/config/fastfetch/ff.sh"
LOCAL="$HOME/.zshrc_local"   # every theme loads it, and none overwrites it
LINE="alias ff='\"$FF\"'"
# plain `fastfetch` opens ff; with any arguments it is still the real one
SHIM="fastfetch() { if [ \$# -eq 0 ]; then \"$FF\"; else command fastfetch \"\$@\"; fi; }"

die() { echo "fastfetch-config: $1" >&2; exit 1; }

# any ff alias or function that is already there, ours or not
defined() { [ -f "$LOCAL" ] && grep -qE '^[[:space:]]*(alias[[:space:]]+ff=|(function[[:space:]]+)?ff[[:space:]]*\(\))' "$LOCAL"; }
ours()    { [ -f "$LOCAL" ] && grep -E '^[[:space:]]*alias[[:space:]]+ff=' "$LOCAL" | grep -qF 'config/fastfetch/ff.sh'; }

shimmed() { [ -f "$LOCAL" ] && grep -qxF -- "$SHIM" "$LOCAL"; }
taken()   { [ -f "$LOCAL" ] && grep -qE '^[[:space:]]*(alias[[:space:]]+fastfetch=|(function[[:space:]]+)?fastfetch[[:space:]]*\(\))' "$LOCAL"; }
# start on a new line even if the file does not end with one
append()  { [ ! -s "$LOCAL" ] || [ -z "$(tail -c1 "$LOCAL")" ] || echo >> "$LOCAL"
            printf '\n# %s\n%s\n' "$1" "$2" >> "$LOCAL"; }

case "${1:-}" in
  '') ;;
  --status)
    for tool in fastfetch python3; do
      if command -v "$tool" >/dev/null 2>&1; then echo "$tool: installed"
      else echo "$tool: not installed"; fi
    done
    if ours; then echo "ff alias: set"
    elif defined; then echo "ff alias: ff is something else in $LOCAL"
    else echo "ff alias: not set"; fi
    if shimmed; then echo "fastfetch opens ff: yes"
    else echo "fastfetch opens ff: no"; fi
    exit 0 ;;
  *) die "usage: fastfetch-config.sh [--status]" ;;
esac

[ -f "$FF" ] || die "missing $FF"
case "$REPO_ROOT" in *[\'\"\$\`\\]*) die "the repo path has quotes, \$ or backslashes in it" ;; esac

if ! command -v fastfetch >/dev/null 2>&1; then
  [ "$PKG_MGR" = brew ] || die "install fastfetch, then run this again"
  brew install fastfetch
  command -v fastfetch >/dev/null 2>&1 || die "fastfetch did not install"
fi
command -v python3 >/dev/null 2>&1 \
  || echo "Note: python3 is missing, so ff will show no art."

if ours; then
  echo "ff is already set up in $LOCAL"
elif defined; then
  echo "Left alone: $LOCAL already has its own ff. To use this one, add:"
  echo "  $LINE"
  exit 0
else
  append "fastfetch with art that fits the terminal" "$LINE"
  echo "Added ff to $LOCAL. Open a new shell, then run: ff"
fi

if shimmed; then
  echo "fastfetch already opens ff"
elif taken; then
  echo "Left alone: $LOCAL already has its own fastfetch."
else
  append "plain fastfetch opens ff" "$SHIM"
  echo "In new shells, plain fastfetch now opens ff."
fi
