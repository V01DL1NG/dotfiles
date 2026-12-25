#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=scripts/lib/platform.sh
. "$REPO_ROOT/scripts/lib/platform.sh"

NVIM_DIR="$HOME/.config/nvim"
NVIM_INIT="$NVIM_DIR/init.lua"
BACKUP="$NVIM_INIT.backup.$(date +%Y%m%d%H%M%S)"

# Install neovim if missing
if ! command -v nvim >/dev/null 2>&1; then
  echo "Installing neovim..."
  $PKG_INSTALL "$(pkg neovim)"
else
  echo "neovim already installed: $(nvim --version | head -1)"
fi

# Install LSP servers via brew (macOS) or skip with a note on Linux
# lua-language-server is brew-only; on Linux install manually or via Mason
if ! command -v lua-language-server >/dev/null 2>&1; then
  _p="$(pkg lua-ls)"; if [ -n "$_p" ]; then
    echo "Installing lua-language-server..."
    $PKG_INSTALL "$_p"
  else
    echo "Warning: lua-language-server not available via $PKG_MGR — install manually or use Mason inside nvim." >&2
  fi
else
  echo "lua-language-server already installed"
fi

# npm-based LSP servers (cross-platform via Node.js)
for npm_pkg in pyright typescript typescript-language-server bash-language-server; do
  if ! command -v "$npm_pkg" >/dev/null 2>&1; then
    if command -v npm >/dev/null 2>&1; then
      echo "Installing $npm_pkg via npm..."
      npm install -g "$npm_pkg"
    else
      echo "Warning: $npm_pkg not found. Install Node.js and npm for LSP support." >&2
    fi
  else
    echo "$npm_pkg already installed"
  fi
done

# shellcheck powers bash-language-server diagnostics
if ! command -v shellcheck >/dev/null 2>&1; then
  echo "Installing shellcheck..."
  $PKG_INSTALL "$(pkg shellcheck)" || echo "Warning: shellcheck not installed — bash diagnostics will be limited." >&2
else
  echo "shellcheck already installed"
fi

# Create nvim config directory
mkdir -p "$NVIM_DIR"

# Back up existing config if it's a regular file (not already a symlink)
if [ -f "$NVIM_INIT" ] && [ ! -L "$NVIM_INIT" ]; then
  echo "Backing up $NVIM_INIT to $BACKUP"
  cp "$NVIM_INIT" "$BACKUP"
fi

# Symlink config into place
echo "Linking init.lua → $NVIM_INIT"
ln -sf "$REPO_ROOT/config/init.lua" "$NVIM_INIT"

echo ""
echo "Done. To apply:"
echo "  - Open neovim: nvim"
echo "  - Plugins will auto-install on first launch via lazy.nvim"
