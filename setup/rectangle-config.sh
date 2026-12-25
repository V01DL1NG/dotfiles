#!/usr/bin/env bash
# rectangle-config.sh — apply the shortcuts in config/rectangle.conf to
# Rectangle. Your current settings are backed up first.
#
# Usage:
#   ./setup/rectangle-config.sh             # apply
#   ./setup/rectangle-config.sh --dry-run   # show what would be set
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=scripts/lib/platform.sh
. "$REPO_ROOT/scripts/lib/platform.sh"

DOMAIN="com.knollsoft.Rectangle"
APP="${DOTFILES_RECTANGLE_APP:-/Applications/Rectangle.app}"
CONF="${DOTFILES_RECTANGLE_CONF:-$REPO_ROOT/config/rectangle.conf}"

die() { echo "rectangle-config: $1" >&2; exit 1; }

DRY_RUN=false
case "${1:-}" in
  '') ;;
  --dry-run) DRY_RUN=true ;;
  *) die "usage: rectangle-config.sh [--dry-run]" ;;
esac

# macOS key codes name a physical key, so these hold on Czech and US layouts
key_code() {
  case "$1" in
    h) echo 4 ;; j) echo 38 ;; k) echo 40 ;; l) echo 37 ;;
    u) echo 32 ;; i) echo 34 ;; n) echo 45 ;; m) echo 46 ;;
    d) echo 2 ;; f) echo 3 ;; g) echo 5 ;; e) echo 14 ;; t) echo 17 ;; c) echo 8 ;;
    return) echo 36 ;; delete) echo 51 ;;
    *) return 1 ;;
  esac
}

modifier_flags() {
  case "$1" in
    ctrl+opt)     echo 786432 ;;
    ctrl+opt+cmd) echo 1835008 ;;
    *) return 1 ;;
  esac
}

# Read the whole file first: a mistake in it must change nothing
[ -f "$CONF" ] || die "missing $CONF"
actions=(); codes=(); flags=(); shown=()
while read -r action mods key extra; do
  case "$action" in ''|'#'*) continue ;; esac
  [[ "$action" =~ ^[a-zA-Z]+$ ]] || die "not an action name: $action"
  if [ "$mods" = none ]; then
    actions+=("$action"); codes+=(""); flags+=(""); shown+=("(no shortcut)")
    continue
  fi
  [ -z "${extra:-}" ] || die "too much on the line for $action"
  code="$(key_code "${key:-}")" || die "unknown key for $action: ${key:-none}"
  flag="$(modifier_flags "$mods")" || die "unknown modifiers for $action: $mods"
  actions+=("$action"); codes+=("$code"); flags+=("$flag"); shown+=("$mods $key")
done < "$CONF"
[ ${#actions[@]} -gt 0 ] || die "no shortcuts in $CONF"

if $DRY_RUN; then
  for i in "${!actions[@]}"; do printf '  %-18s %s\n' "${actions[$i]}" "${shown[$i]}"; done
  exit 0
fi

[ "$DOTFILES_OS" = macos ] || die "Rectangle is for macOS only"
[ -d "$APP" ] || die "Rectangle is not installed (brew install --cask rectangle)"

# A running Rectangle would write its own settings back, so quit it first
osascript -e 'quit app "Rectangle"' >/dev/null 2>&1 || true
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x Rectangle >/dev/null 2>&1 || break; sleep 0.3; done
if pgrep -x Rectangle >/dev/null 2>&1; then die "Rectangle is still running. Quit it, then try again."; fi

backup_dir="$HOME/.dotfiles-backups/rectangle"
mkdir -p "$backup_dir"
backup="$(mktemp "$backup_dir/settings-$(date +%Y%m%d_%H%M%S).XXXXXX")"
if ! defaults export "$DOMAIN" "$backup"; then
  rm -f "$backup"
  open "$APP" || true
  die "could not back up the current settings; nothing was changed"
fi

for i in "${!actions[@]}"; do
  if [ -n "${codes[$i]}" ]; then
    defaults write "$DOMAIN" "${actions[$i]}" -dict keyCode -int "${codes[$i]}" modifierFlags -int "${flags[$i]}"
  else
    defaults write "$DOMAIN" "${actions[$i]}" -dict
  fi
done
defaults write "$DOMAIN" launchOnLogin -bool true

open "$APP"
echo "Rectangle shortcuts applied (${#actions[@]} actions)."
echo "Old settings: $backup"
echo "To restore them: quit Rectangle, then: defaults import $DOMAIN \"$backup\""
echo "If nothing moves, allow Rectangle in System Settings → Privacy & Security → Accessibility."
