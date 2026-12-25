#!/usr/bin/env bash
# karabiner-config.sh — link ~/.config/karabiner to config/karabiner in this
# repo. Whatever is there now is backed up first.
#
# The whole folder is linked, not karabiner.json alone: Karabiner replaces the
# file when it saves, which would break a link to the file.
#
# Usage:
#   ./setup/karabiner-config.sh             # apply
#   ./setup/karabiner-config.sh --dry-run   # show what would change
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=scripts/lib/platform.sh
. "$REPO_ROOT/scripts/lib/platform.sh"
# shellcheck source=scripts/lib/backup.sh
. "$REPO_ROOT/scripts/lib/backup.sh"

APP="${DOTFILES_KARABINER_APP:-/Applications/Karabiner-Elements.app}"
SRC="$REPO_ROOT/config/karabiner"
TARGET="$HOME/.config/karabiner"

die() { echo "karabiner-config: $1" >&2; exit 1; }

DRY_RUN=false
case "${1:-}" in
  '') ;;
  --dry-run) DRY_RUN=true ;;
  *) die "usage: karabiner-config.sh [--dry-run]" ;;
esac

[ -f "$SRC/karabiner.json" ] || die "missing $SRC/karabiner.json"
# a broken file would leave Karabiner with no remaps at all
if command -v jq >/dev/null 2>&1; then
  jq -e . "$SRC/karabiner.json" >/dev/null || die "$SRC/karabiner.json is not valid JSON"
elif command -v python3 >/dev/null 2>&1; then
  python3 -I -m json.tool "$SRC/karabiner.json" >/dev/null || die "$SRC/karabiner.json is not valid JSON"
fi

# Karabiner may miss edits made through the link, so restart the part that reads it
reload_karabiner() {
  if launchctl kickstart -k "gui/$(id -u)/org.pqrs.service.agent.Karabiner-Console-User-Server-v3" >/dev/null 2>&1; then
    echo "Karabiner reloaded."
  else
    echo "If the keys don't change, quit and reopen Karabiner-Elements."
  fi
}

if [ -L "$TARGET" ] && [ "$(readlink "$TARGET")" = "$SRC" ]; then
  echo "Karabiner config already linked: $TARGET → $SRC"
  $DRY_RUN || reload_karabiner
  exit 0
fi

if $DRY_RUN; then
  if [ -e "$TARGET" ] || [ -L "$TARGET" ]; then echo "  back up $TARGET"; fi
  echo "  link $TARGET → $SRC"
  exit 0
fi

[ "$DOTFILES_OS" = macos ] || die "Karabiner-Elements is for macOS only"
[ -d "$APP" ] || die "Karabiner-Elements is not installed (brew install --cask karabiner-elements)"

backup=""
if [ -e "$TARGET" ] || [ -L "$TARGET" ]; then
  backup="$(backup_path "$TARGET" "$(date +%Y%m%d_%H%M%S)")"
  mv "$TARGET" "$backup"
fi
mkdir -p "$(dirname "$TARGET")"
ln -s "$SRC" "$TARGET"

echo "Karabiner config linked: $TARGET → $SRC"
[ -z "$backup" ] || echo "Old config: $backup"
reload_karabiner
