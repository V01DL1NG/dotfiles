#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/platform.sh
. "$SCRIPT_DIR/scripts/lib/platform.sh"

echo "=================================="
echo "  Shell Config - Full Setup"
echo "=================================="
echo ""
echo "Platform: $DOTFILES_OS (package manager: $PKG_MGR)"
echo ""
# Usage: ./install-all.sh [profile]
THEME_ARGS=("$@")
STATE_FILE="$HOME/.config/dotfiles/state"

# The shell profile is installed once. With no argument, an already recorded
# profile is left alone (update it with ./update.sh).
install_profile() {
  echo ""
  echo "-- [Shell profile] --"
  if [ ${#THEME_ARGS[@]} -gt 0 ]; then
    bash "$SCRIPT_DIR/choose-profile.sh" "${THEME_ARGS[@]}"
  elif grep -qE '^(theme|profile)=' "$STATE_FILE" 2>/dev/null; then
    echo "Keeping the installed theme: $(grep -E '^(theme|profile)=' "$STATE_FILE" | head -1 | cut -d= -f2)"
  else
    bash "$SCRIPT_DIR/choose-profile.sh"
  fi
}

scripts=(
  "tools-config.sh:Terminal tools (fzf, bat, lazygit, btop, zsh plugins)"
  "git-config.sh:Git config + delta"
  "nvim-config.sh:Neovim + LSP servers"
  "ssh-config.sh:SSH config"
  "fastfetch-config.sh:Fastfetch (ff)"
  "font-config.sh:Nerd Font for the prompt and terminal"
)

for entry in "${scripts[@]}"; do
  script="${entry%%:*}"
  desc="${entry#*:}"

  echo ""
  echo "-- [$desc] --"

  if [ -f "$SCRIPT_DIR/setup/$script" ]; then
    bash "$SCRIPT_DIR/setup/$script"
  else
    echo "Warning: $script not found, skipping."
  fi
  # the profile goes in once the tools it needs are installed
  if [ "$script" = "tools-config.sh" ]; then
    # it installs a newer bash than macOS ships; forget the cached /bin/bash so
    # the later scripts (ssh-config, tmux-config) get it
    hash -r
    install_profile
  fi
done

# The media player and Spotify are optional, so ask first; Enter adds the player
if [ "$DOTFILES_OS" = "macos" ]; then
  echo ""
  echo "-- [Media player] --"
  answer=n
  if [ -t 0 ]; then
    printf 'Add the media player, mmm (Spotify, Apple Music)? [Y/n] '
    read -r answer || answer=n
  fi
  case "$answer" in
    ''|y|Y|yes)
      bash "$SCRIPT_DIR/update.sh" add player \
        || echo "Warning: mmm was not added; run ./update.sh add player again." ;;
    *) echo "Skipped. Add it any time: ./update.sh add player" ;;
  esac

  answer=""
  if [ -t 0 ]; then
    printf 'Set up Spotify search and library? It signs in to Spotify (Premium). [y/N] '
    read -r answer || answer=""
  fi
  case "$answer" in
    y|Y|yes)
      bash "$SCRIPT_DIR/setup/spotify-config.sh" \
        || echo "Warning: Spotify setup did not finish; run ./setup/spotify-config.sh again." ;;
    *) echo "Skipped. Set it up any time: ./setup/spotify-config.sh" ;;
  esac
fi

# tmux-config.sh — moved to end for interactive customisation prompt
echo ""
echo "-- [Tmux + customisation] --"
if [ -f "$SCRIPT_DIR/setup/tmux-config.sh" ]; then
  bash "$SCRIPT_DIR/setup/tmux-config.sh"
else
  echo "Warning: tmux-config.sh not found, skipping."
fi

# macos-defaults.sh — macOS only, interactive by design
# (bootstrap.sh applies the 'minimal' preset itself, so it skips this)
echo ""
if [ "$DOTFILES_OS" = "macos" ] && [ "${DOTFILES_SKIP_MACOS_DEFAULTS:-}" != 1 ]; then
  echo "-- [macOS System Defaults] --"
  if [ -f "$SCRIPT_DIR/setup/macos-defaults.sh" ]; then
    bash "$SCRIPT_DIR/setup/macos-defaults.sh"
  else
    echo "Warning: macos-defaults.sh not found, skipping."
  fi
fi

echo ""
echo "=================================="
echo "  Setup complete!"
echo "=================================="
echo ""
echo "Next steps:"
echo "  1. Run: source ~/.zshrc"
echo "  2. Open neovim — plugins auto-install on first launch"
echo "  3. In tmux, press Ctrl+a r to reload config"
if [ "$DOTFILES_OS" = "macos" ]; then
  echo "  4. In iTerm2, set the 'Dotfiles' profile as the default"
fi
echo "  5. Generate SSH key: ssh-keygen -t ed25519"
