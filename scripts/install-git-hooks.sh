#!/usr/bin/env bash
# install-git-hooks.sh — turn on the checks that run before each commit (.githooks/).
# Safe to run again. Undo with: git config --unset core.hooksPath
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
chmod +x .githooks/*
git config core.hooksPath .githooks
echo "Git hooks on: $(git config core.hooksPath)"
command -v gitleaks >/dev/null 2>&1 || echo "Tip: brew install gitleaks, so the hooks can look for secrets."
[ -s "${DOTFILES_PUBLIC_DENYLIST:-$HOME/.config/dotfiles/public-denylist}" ] \
  || echo "Tip: list words only you know in ~/.config/dotfiles/public-denylist (one per line)."
