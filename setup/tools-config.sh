#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=scripts/lib/platform.sh
. "$REPO_ROOT/scripts/lib/platform.sh"

# Install terminal productivity tools

# Required tools. pkg answers nothing when this package manager has no package
install_tool() {
  local name
  name="$(pkg "$1")"
  if [ -n "$name" ]; then $PKG_INSTALL "$name"
  else echo "Skipping $1 (not available via $PKG_MGR; bootstrap-server.sh installs it)"; fi
}
for tool in fzf bat eza fd zoxide btop direnv; do install_tool "$tool"; done

# zsh plugins — brew only; on Linux, these are loaded via the zsh plugin manager
if [ "$PKG_MGR" = "brew" ]; then
  # macOS ships bash 3.2; ssh-config.sh, tmux-config.sh and profile.sh need 4+
  $PKG_INSTALL bash
  $PKG_INSTALL zsh-autosuggestions
  $PKG_INSTALL zsh-syntax-highlighting
  $PKG_INSTALL zsh-history-substring-search
else
  echo "Skipping zsh plugins (managed via zsh plugin manager on Linux)"
fi

# Optional tools — may not be available in all package repos
_p="$(pkg atuin)"; [ -n "$_p" ] && $PKG_INSTALL "$_p" || echo "Skipping atuin (not available via $PKG_MGR — install manually from https://atuin.sh)"
_p="$(pkg lazygit)"; [ -n "$_p" ] && $PKG_INSTALL "$_p" || echo "Skipping lazygit (not available via $PKG_MGR — install via PPA or manually)"

# fzf installs keybindings and completion separately
if command -v fzf >/dev/null 2>&1; then
  echo "fzf keybindings will be loaded via .zshrc"
fi

# atuin sync setup — configure if ATUIN_KEY is present in the environment
# To enable cross-machine history sync:
#   1. Register: atuin register -u <user> -e <email> -p <password>
#   OR log in:   atuin login -u <user> -p <password>
#   2. Add to roles/secrets.zsh: export ATUIN_KEY="$(secret atuin-key)"
#   Sync runs automatically in the background on shell start (see zshrc).
if command -v atuin >/dev/null 2>&1; then
  echo ""
  echo "atuin installed. To enable cross-machine history sync:"
  echo "  atuin register -u <username> -e <email> -p <password>"
  echo "  Then add ATUIN_KEY to roles/secrets.zsh"
fi

echo ""
echo "Done. Tools installed:"
echo "  fzf                        - fuzzy finder (ctrl-r, ctrl-t, alt-c)"
echo "  bat                        - syntax-highlighted cat"
echo "  lazygit                    - terminal git UI (alias: lg)"
echo "  btop                       - system monitor (alias: top)"
echo "  fd                         - fast find, powers fzf file search"
echo "  zsh-autosuggestions        - ghost text from history"
echo "  zsh-syntax-highlighting    - command coloring"
echo "  zsh-history-substring-search - up/down matches anywhere in command"
echo "  zoxide                     - smart cd (z <partial-name>)"
echo "  atuin                      - history database (ctrl-r)"
echo "  direnv                     - auto-load .envrc per directory"
echo ""
echo "Run: source ~/.zshrc  (or open a new terminal)"
