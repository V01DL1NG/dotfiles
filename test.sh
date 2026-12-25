#!/usr/bin/env bash
# Test suite — verifies the dotfiles setup is complete and correctly symlinked.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PASS=0; FAIL=0; WARN=0

pass() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
warn() { echo "  ! $1"; WARN=$((WARN + 1)); }
section() { echo ""; echo "── $1"; }

# ── check_symlink <link> <expected_target>
check_symlink() {
  local link="$1" target="$2" actual
  if [ -L "$link" ]; then
    actual="$(readlink "$link")"
    if [ "$actual" = "$target" ]; then
      pass "$link"
    else
      warn "$link is a symlink but points to $actual (expected $target)"
    fi
  elif [ -e "$link" ]; then
    warn "$link exists as a regular file — re-run the install script to symlink it"
  else
    fail "$link missing"
  fi
}

# ════════════════════════════════════════════════
section "Tools"
# ════════════════════════════════════════════════

for tool in oh-my-posh eza bat fzf fd lazygit btop delta tmux nvim \
            zoxide atuin direnv; do
  if command -v "$tool" >/dev/null 2>&1; then
    pass "$tool"
  else
    fail "$tool not installed"
  fi
done

# ════════════════════════════════════════════════
section "Zsh Plugins"
# ════════════════════════════════════════════════

ZSH_PLUGIN_DIR="/opt/homebrew/share"
for plugin in \
  zsh-autosuggestions/zsh-autosuggestions.zsh \
  zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
  zsh-history-substring-search/zsh-history-substring-search.zsh; do
  if [ -f "$ZSH_PLUGIN_DIR/$plugin" ]; then
    pass "$(dirname "$plugin")"
  else
    fail "$(dirname "$plugin") not found at $ZSH_PLUGIN_DIR/$plugin"
  fi
done

# ════════════════════════════════════════════════
section "Shell Profile"
# ════════════════════════════════════════════════

# shellcheck source=scripts/lib/themes.sh
. "$SCRIPT_DIR/scripts/lib/themes.sh"

# Theme files are local copies; the state file records which theme they are
THEME="$(theme_current "$HOME/.config/dotfiles/state")"
if [ -n "$THEME" ]; then
  pass "installed theme: $THEME"
else
  fail "no theme recorded — run ./choose-profile.sh"
fi
if [ -f "$HOME/.zshrc" ]; then
  # shellcheck disable=SC2088  # ~ in message is intentional
  pass "~/.zshrc exists"
else
  # shellcheck disable=SC2088  # ~ in message is intentional
  fail "~/.zshrc missing"
fi

# ════════════════════════════════════════════════
section "Symlinks"
# ════════════════════════════════════════════════

check_symlink "$HOME/.gitconfig"                "$SCRIPT_DIR/config/gitconfig"
check_symlink "$HOME/.tmux.conf"                "$SCRIPT_DIR/config/tmux.conf"
check_symlink "$HOME/.config/nvim/init.lua"     "$SCRIPT_DIR/config/init.lua"
check_symlink "$HOME/.ssh/config"               "$SCRIPT_DIR/config/ssh_config"
check_symlink "$HOME/.tmux/now-playing.sh"      "$SCRIPT_DIR/scripts/now-playing.sh"
check_symlink "$HOME/.tmux/tmux-sessionizer.sh" "$SCRIPT_DIR/scripts/tmux-sessionizer.sh"
check_symlink "$HOME/.tmux/tmux-command-box.sh" "$SCRIPT_DIR/scripts/tmux-command-box.sh"

# ════════════════════════════════════════════════
section "Oh-My-Posh Theme"
# ════════════════════════════════════════════════

if [ -n "$THEME" ] && [ "$(theme_style_get "$SCRIPT_DIR" "${THEME#* }" engine)" = "oh-my-posh" ]; then
  OMP_THEME="$HOME/oh-my-posh/dotfiles.omp.json"
  # before ./update.sh has run, the prompt file still has the profile's name
  grep -q '^profile=' "$HOME/.config/dotfiles/state" 2>/dev/null &&
    OMP_THEME="$HOME/oh-my-posh/${THEME% *}.omp.json"
  if [ -f "$OMP_THEME" ]; then
    if python3 -I -c "import json, sys; json.load(open(sys.argv[1]))" "$OMP_THEME" 2>/dev/null; then
      pass "$(basename "$OMP_THEME") valid JSON"
    else
      fail "$(basename "$OMP_THEME") invalid JSON"
    fi
  else
    fail "$(basename "$OMP_THEME") missing"
  fi
else
  pass "not used by this theme"
fi

# ════════════════════════════════════════════════
section "Tmux Plugins"
# ════════════════════════════════════════════════

if [ -d "$HOME/.tmux/plugins/tpm" ]; then
  pass "TPM"
else
  fail "TPM not found — start tmux and press Ctrl+a I to install"
fi
for plugin in tmux-resurrect tmux-continuum; do
  if [ -d "$HOME/.tmux/plugins/$plugin" ]; then
    pass "$plugin"
  else
    fail "$plugin not found"
  fi
done

# ════════════════════════════════════════════════
section "iTerm2"
# ════════════════════════════════════════════════

if ! profile_wants iterm; then
  pass "iTerm2 not installed: no profile expected"
elif [ -f "$HOME/Library/Application Support/iTerm2/DynamicProfiles/dotfiles.json" ]; then
  pass "Dotfiles dynamic profile installed"
else
  fail "Dotfiles iTerm2 profile missing — run ./choose-profile.sh"
fi

# the template is JSON once its placeholders are filled in
if python3 -I - "$SCRIPT_DIR/themes/apps/iterm.json" <<'PY' 2>/dev/null
import json, re, sys
text = re.sub(r"@\w+:iterm@", '"Red Component": 0', open(sys.argv[1]).read())
profiles = json.loads(text)["Profiles"]
guids = [p["Guid"] for p in profiles]
ok = len(guids) == len(set(guids)) and all(
    p.get("Option Key Sends") == 2 and p.get("Right Option Key Sends") == 0 for p in profiles)
sys.exit(0 if ok else 1)
PY
then
  pass "iTerm2 template: unique GUIDs, left Option = Esc+, right Option = Normal"
else
  fail "iTerm2 template: bad JSON, repeated GUID or wrong Option keys"
fi

# ════════════════════════════════════════════════
section "Neovim"
# ════════════════════════════════════════════════

if nvim --headless +q 2>/dev/null; then
  pass "nvim starts cleanly"
else
  fail "nvim exited with errors on startup"
fi

# nvim_true <lua expression> — succeeds if the expression is true in a loaded config
nvim_true() {
  [ "$(nvim --headless -c "lua io.stdout:write(tostring($1))" -c 'qa!' 2>/dev/null)" = "true" ]
}

if nvim_true 'vim.fn.maparg("<Leader>f", "n"):find("NvimTree") == nil'; then
  pass "<Leader>f no longer shadows the Telescope maps"
else
  fail "<Leader>f is still mapped to NvimTree — <Leader>ff/fg/fb/fh will lag"
fi

if nvim_true 'vim.fn.maparg("<Leader>e", "n"):find("NvimTreeFocus") ~= nil'; then
  pass "<Leader>e focuses the file explorer"
else
  fail "<Leader>e is not mapped to NvimTreeFocus"
fi

if nvim_true 'vim.fn.maparg("<M-h>", "n"):find("TmuxNavigateLeft") ~= nil and vim.fn.maparg("<M-l>", "n"):find("TmuxNavigateRight") ~= nil'; then
  pass "Option+h/l mapped to tmux-aware navigation"
else
  fail "Option+h/l not mapped — open nvim once so lazy.nvim installs vim-tmux-navigator"
fi

if nvim_true 'vim.fn.maparg("<C-h>", "n") ~= ""'; then
  pass "Ctrl+h window navigation still mapped"
else
  fail "Ctrl+h window navigation was lost"
fi

if nvim_true 'vim.lsp.is_enabled("bashls")'; then
  pass "bashls enabled"
else
  fail "bashls not enabled"
fi

LAZY_DIR="$HOME/.local/share/nvim/lazy"
if [ -d "$LAZY_DIR" ] && [ -n "$(ls -A "$LAZY_DIR" 2>/dev/null)" ]; then
  pass "lazy.nvim plugins installed"
else
  warn "lazy.nvim not yet bootstrapped — open nvim once to install plugins"
fi

# ════════════════════════════════════════════════
section "Git"
# ════════════════════════════════════════════════

pager=$(git config --global core.pager 2>/dev/null || true)
if echo "$pager" | grep -q "delta"; then
  pass "delta configured as pager"
else
  fail "delta not set as git pager"
fi

if [ "$(git config --global pull.rebase 2>/dev/null)" = "true" ]; then
  pass "pull.rebase = true"
else
  warn "pull.rebase not set to true"
fi

if [ "$(git config --global rerere.enabled 2>/dev/null)" = "true" ]; then
  pass "rerere.enabled = true"
else
  warn "rerere.enabled not set"
fi

# ════════════════════════════════════════════════
section "Linux Platform — Syntax Checks"
# ════════════════════════════════════════════════

syntax_check() {
  local file="$1"
  if bash -n "$SCRIPT_DIR/$file" 2>/dev/null; then
    pass "bash -n $file"
  else
    fail "bash -n $file — syntax error"
  fi
}

syntax_check scripts/lib/platform.sh
syntax_check setup/tools-config.sh
syntax_check setup/git-config.sh
syntax_check setup/tmux-config.sh
syntax_check setup/nvim-config.sh
syntax_check install-all.sh
syntax_check choose-profile.sh
syntax_check doctor.sh
syntax_check bootstrap-server.sh
syntax_check setup/macos-defaults.sh
syntax_check setup/touchid-sudo.sh
syntax_check setup/dock-config.sh
syntax_check setup/ssh-config.sh
syntax_check setup/font-config.sh
syntax_check setup/statusline-customize.sh
syntax_check scripts/tmux-sessionizer.sh
syntax_check scripts/tmux-command-box.sh
syntax_check tests/test-brewfile.sh
syntax_check scripts/brewfile-maker.sh
syntax_check tests/test-brewfile-maker.sh
syntax_check tests/test-migration-doc.sh
syntax_check tests/test-brew-path.sh
syntax_check scripts/ssh-export.sh
syntax_check tests/test-ssh-export.sh
syntax_check tests/test-yazi-function.sh
syntax_check tests/test-clipboard.sh
syntax_check tests/test-themes.sh
syntax_check scripts/lib/themes.sh
syntax_check scripts/lib/theme-picker.sh
syntax_check scripts/theme-preview.sh
syntax_check tests/test-layout.sh
syntax_check tests/test-relocate.sh
syntax_check scripts/lib/layout.sh
syntax_check scripts/lib/container.sh
syntax_check tests/test-nvim-look.sh
syntax_check tests/test-container-safety.sh
syntax_check setup/fastfetch-config.sh
syntax_check tests/test-fastfetch.sh
syntax_check scripts/sp.sh
syntax_check tests/test-sp.sh
syntax_check scripts/sp-find.sh
syntax_check tests/test-sp-find.sh
syntax_check tests/test-profile-push.sh
syntax_check tests/test-public-safe.sh
syntax_check scripts/lib/public-safe.sh
syntax_check tests/test-git-hooks.sh
syntax_check scripts/install-git-hooks.sh
syntax_check tests/test-apply-rulesets.sh
syntax_check scripts/apply-rulesets.sh
syntax_check tests/test-workflows.sh
syntax_check tests/test-pr-merge.sh
syntax_check scripts/pr-merge.sh
syntax_check tests/test-prompt-branch.sh
syntax_check tests/test-doctor.sh
syntax_check tests/test-brew-drift.sh
syntax_check scripts/lib/brew-drift.sh
syntax_check scripts/lib/mmm.sh
syntax_check dot.sh
syntax_check scripts/lib/menu.sh
syntax_check tests/test-menu.sh
syntax_check tests/test-setup-menus.sh
syntax_check tests/test-bootstrap-bash.sh
syntax_check tests/test-mmm.sh

# ════════════════════════════════════════════════
section "Install Path — test-install-path.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-install-path.sh" >/dev/null 2>&1; then
  pass "test-install-path.sh passed"
else
  fail "test-install-path.sh — one or more checks failed (run ./tests/test-install-path.sh for details)"
fi

# ════════════════════════════════════════════════
section "Fastfetch — test-fastfetch.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-fastfetch.sh" >/dev/null 2>&1; then
  pass "test-fastfetch.sh passed"
else
  fail "test-fastfetch.sh — one or more checks failed (run ./tests/test-fastfetch.sh for details)"
fi

# ════════════════════════════════════════════════
section "Spotify command — test-sp.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-sp.sh" >/dev/null 2>&1; then
  pass "test-sp.sh passed"
else
  fail "test-sp.sh — one or more checks failed (run ./tests/test-sp.sh for details)"
fi

# ════════════════════════════════════════════════
section "Spotify search — test-sp-find.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-sp-find.sh" >/dev/null 2>&1; then
  pass "test-sp-find.sh passed"
else
  fail "test-sp-find.sh — one or more checks failed (run ./tests/test-sp-find.sh for details)"
fi

# ════════════════════════════════════════════════
section "Profile push — test-profile-push.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-profile-push.sh" >/dev/null 2>&1; then
  pass "test-profile-push.sh passed"
else
  fail "test-profile-push.sh — one or more checks failed (run ./tests/test-profile-push.sh for details)"
fi

# ════════════════════════════════════════════════
section "Safe to publish — test-public-safe.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-public-safe.sh" >/dev/null 2>&1; then
  pass "test-public-safe.sh passed"
else
  fail "test-public-safe.sh — one or more checks failed (run ./tests/test-public-safe.sh for details)"
fi

# ════════════════════════════════════════════════
section "Git hooks — test-git-hooks.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-git-hooks.sh" >/dev/null 2>&1; then
  pass "test-git-hooks.sh passed"
else
  fail "test-git-hooks.sh — one or more checks failed (run ./tests/test-git-hooks.sh for details)"
fi

# ════════════════════════════════════════════════
section "Branch rules — test-apply-rulesets.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-apply-rulesets.sh" >/dev/null 2>&1; then
  pass "test-apply-rulesets.sh passed"
else
  fail "test-apply-rulesets.sh — one or more checks failed (run ./tests/test-apply-rulesets.sh for details)"
fi

# ════════════════════════════════════════════════
section "GitHub Actions rules — test-workflows.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-workflows.sh" >/dev/null 2>&1; then
  pass "test-workflows.sh passed"
else
  fail "test-workflows.sh — one or more checks failed (run ./tests/test-workflows.sh for details)"
fi

# ════════════════════════════════════════════════
section "Guarded merge — test-pr-merge.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-pr-merge.sh" >/dev/null 2>&1; then
  pass "test-pr-merge.sh passed"
else
  fail "test-pr-merge.sh — one or more checks failed (run ./tests/test-pr-merge.sh for details)"
fi

# ════════════════════════════════════════════════
section "Prompt branch — test-prompt-branch.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-prompt-branch.sh" >/dev/null 2>&1; then
  pass "test-prompt-branch.sh passed"
else
  fail "test-prompt-branch.sh — one or more checks failed (run ./tests/test-prompt-branch.sh for details)"
fi

if bash "$SCRIPT_DIR/tests/test-bootstrap-bash.sh" >/dev/null 2>&1; then
  pass "test-bootstrap-bash.sh passed"
else
  fail "test-bootstrap-bash.sh — one or more checks failed"
fi

if bash "$SCRIPT_DIR/tests/test-dot.sh" >/dev/null 2>&1; then
  pass "test-dot.sh passed"
else
  fail "test-dot.sh — one or more checks failed"
fi

if bash "$SCRIPT_DIR/tests/test-menu.sh" >/dev/null 2>&1; then
  pass "test-menu.sh passed"
else
  fail "test-menu.sh — one or more checks failed"
fi

if bash "$SCRIPT_DIR/tests/test-setup-menus.sh" >/dev/null 2>&1; then
  pass "test-setup-menus.sh passed"
else
  fail "test-setup-menus.sh — one or more checks failed"
fi

if bash "$SCRIPT_DIR/tests/test-mmm.sh" >/dev/null 2>&1; then
  pass "test-mmm.sh passed"
else
  fail "test-mmm.sh — one or more checks failed (run ./tests/test-mmm.sh for details)"
fi

# ════════════════════════════════════════════════
section "Git Config — test-git-config.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-git-config.sh" >/dev/null 2>&1; then
  pass "test-git-config.sh passed"
else
  fail "test-git-config.sh — one or more checks failed (run ./tests/test-git-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "Brewfile — test-brewfile.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-brewfile.sh" >/dev/null 2>&1; then
  pass "test-brewfile.sh passed"
else
  fail "test-brewfile.sh — one or more checks failed (run ./tests/test-brewfile.sh for details)"
fi

# ════════════════════════════════════════════════
section "Yazi Function — test-yazi-function.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-yazi-function.sh" >/dev/null 2>&1; then
  pass "test-yazi-function.sh passed"
else
  fail "test-yazi-function.sh — one or more checks failed (run ./tests/test-yazi-function.sh for details)"
fi

# ════════════════════════════════════════════════
section "Clipboard — test-clipboard.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-clipboard.sh" >/dev/null 2>&1; then
  pass "test-clipboard.sh passed"
else
  fail "test-clipboard.sh — one or more checks failed (run ./tests/test-clipboard.sh for details)"
fi

# ════════════════════════════════════════════════
section "Themes — test-themes.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-themes.sh" >/dev/null 2>&1; then
  pass "test-themes.sh passed"
else
  fail "test-themes.sh — one or more checks failed (run ./tests/test-themes.sh for details)"
fi

# ════════════════════════════════════════════════
section "Layout — test-layout.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-layout.sh" >/dev/null 2>&1; then
  pass "test-layout.sh passed"
else
  fail "test-layout.sh — one or more checks failed (run ./tests/test-layout.sh for details)"
fi

# ════════════════════════════════════════════════
section "Folder Layout Repair — test-relocate.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-relocate.sh" >/dev/null 2>&1; then
  pass "test-relocate.sh passed"
else
  fail "test-relocate.sh — one or more checks failed (run ./tests/test-relocate.sh for details)"
fi

# ════════════════════════════════════════════════
section "Profile Containers — test-container-safety.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-container-safety.sh" >/dev/null 2>&1; then
  pass "test-container-safety.sh passed"
else
  fail "test-container-safety.sh — one or more checks failed (run ./tests/test-container-safety.sh for details)"
fi

# ════════════════════════════════════════════════
section "SSH Export — test-ssh-export.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-ssh-export.sh" >/dev/null 2>&1; then
  pass "test-ssh-export.sh passed"
else
  fail "test-ssh-export.sh — one or more checks failed (run ./tests/test-ssh-export.sh for details)"
fi

# ════════════════════════════════════════════════
section "Homebrew PATH — test-brew-path.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-brew-path.sh" >/dev/null 2>&1; then
  pass "test-brew-path.sh passed"
else
  fail "test-brew-path.sh — one or more checks failed (run ./tests/test-brew-path.sh for details)"
fi

# ════════════════════════════════════════════════
section "Migration Guide — test-migration-doc.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-migration-doc.sh" >/dev/null 2>&1; then
  pass "test-migration-doc.sh passed"
else
  fail "test-migration-doc.sh — one or more checks failed (run ./tests/test-migration-doc.sh for details)"
fi

# ════════════════════════════════════════════════
section "Brewfile Maker — test-brewfile-maker.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-brewfile-maker.sh" >/dev/null 2>&1; then
  pass "test-brewfile-maker.sh passed"
else
  fail "test-brewfile-maker.sh — one or more checks failed (run ./tests/test-brewfile-maker.sh for details)"
fi

# ════════════════════════════════════════════════
section "Linux Platform — test-platform.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-platform.sh" >/dev/null 2>&1; then
  pass "test-platform.sh passed"
else
  fail "test-platform.sh — one or more checks failed (run ./tests/test-platform.sh for details)"
fi

# ════════════════════════════════════════════════
section "macOS Defaults — test-macos-defaults.sh"
# ════════════════════════════════════════════════

if [ "$(uname -s)" != "Darwin" ]; then
  warn "test-macos-defaults.sh skipped (macOS only)"
elif bash "$SCRIPT_DIR/tests/test-macos-defaults.sh" >/dev/null 2>&1; then
  pass "test-macos-defaults.sh passed"
else
  fail "test-macos-defaults.sh — one or more checks failed (run ./tests/test-macos-defaults.sh for details)"
fi

# ════════════════════════════════════════════════
section "tmux Config — test-tmux-config.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-tmux-config.sh" >/dev/null 2>&1; then
  pass "test-tmux-config.sh passed"
else
  fail "test-tmux-config.sh — one or more checks failed (run ./tests/test-tmux-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "TouchID sudo — test-touchid-sudo.sh"
# ════════════════════════════════════════════════

if [ "$(uname -s)" != "Darwin" ]; then
  warn "test-touchid-sudo.sh skipped (macOS only)"
elif bash "$SCRIPT_DIR/tests/test-touchid-sudo.sh" >/dev/null 2>&1; then
  pass "test-touchid-sudo.sh passed"
else
  fail "test-touchid-sudo.sh — one or more checks failed (run ./tests/test-touchid-sudo.sh for details)"
fi

# ════════════════════════════════════════════════
section "Dock Config — test-dock-config.sh"
# ════════════════════════════════════════════════

if [ "$(uname -s)" != "Darwin" ]; then
  warn "test-dock-config.sh skipped (macOS only)"
elif bash "$SCRIPT_DIR/tests/test-dock-config.sh" >/dev/null 2>&1; then
  pass "test-dock-config.sh passed"
else
  fail "test-dock-config.sh — one or more checks failed (run ./tests/test-dock-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "SSH Config — test-ssh-config.sh"
# ════════════════════════════════════════════════

if [ "$(uname -s)" != "Darwin" ]; then
  warn "test-ssh-config.sh skipped (macOS only)"
elif bash "$SCRIPT_DIR/tests/test-ssh-config.sh" >/dev/null 2>&1; then
  pass "test-ssh-config.sh passed"
else
  fail "test-ssh-config.sh — one or more checks failed (run ./tests/test-ssh-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "Font Config — test-font-config.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-font-config.sh" >/dev/null 2>&1; then
  pass "test-font-config.sh passed"
else
  fail "test-font-config.sh — one or more checks failed (run ./tests/test-font-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "Statusline Customize — test-statusline-customize.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-statusline-customize.sh" >/dev/null 2>&1; then
  pass "test-statusline-customize.sh passed"
else
  fail "test-statusline-customize.sh — one or more checks failed (run ./tests/test-statusline-customize.sh for details)"
fi

# ════════════════════════════════════════════════
section "tmux Sessionizer — test-tmux-sessionizer.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-tmux-sessionizer.sh" >/dev/null 2>&1; then
  pass "test-tmux-sessionizer.sh passed"
else
  fail "test-tmux-sessionizer.sh — one or more checks failed (run ./tests/test-tmux-sessionizer.sh for details)"
fi

# ════════════════════════════════════════════════
section "tmux Command Box — test-tmux-command-box.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-tmux-command-box.sh" >/dev/null 2>&1; then
  pass "test-tmux-command-box.sh passed"
else
  fail "test-tmux-command-box.sh — one or more checks failed (run ./tests/test-tmux-command-box.sh for details)"
fi

# ════════════════════════════════════════════════
section "Now Playing — test-media.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-media.sh" >/dev/null 2>&1; then
  pass "test-media.sh passed"
else
  fail "test-media.sh — one or more checks failed (run ./tests/test-media.sh for details)"
fi

# ════════════════════════════════════════════════
section "Spotify Setup — test-spotify-config.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-spotify-config.sh" >/dev/null 2>&1; then
  pass "test-spotify-config.sh passed"
else
  fail "test-spotify-config.sh — one or more checks failed (run ./tests/test-spotify-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "Rectangle — test-rectangle-config.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-rectangle-config.sh" >/dev/null 2>&1; then
  pass "test-rectangle-config.sh passed"
else
  fail "test-rectangle-config.sh — one or more checks failed (run ./tests/test-rectangle-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "Karabiner — test-karabiner-config.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-karabiner-config.sh" >/dev/null 2>&1; then
  pass "test-karabiner-config.sh passed"
else
  fail "test-karabiner-config.sh — one or more checks failed (run ./tests/test-karabiner-config.sh for details)"
fi

# ════════════════════════════════════════════════
section "Neovim Look — test-nvim-look.sh"
# ════════════════════════════════════════════════

if nvim_look="$(bash "$SCRIPT_DIR/tests/test-nvim-look.sh" 2>&1)"; then
  # without nvim, tmux or the plugins the suite skips, which is not a pass
  if grep -qx 'SKIPPED' <<<"$nvim_look"; then
    warn "test-nvim-look.sh skipped (run ./tests/test-nvim-look.sh for the reason)"
  else
    pass "test-nvim-look.sh passed"
  fi
else
  fail "test-nvim-look.sh — one or more checks failed (run ./tests/test-nvim-look.sh for details)"
fi

# ════════════════════════════════════════════════
section "Keys Role — test-role-keys.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-role-keys.sh" >/dev/null 2>&1; then
  pass "test-role-keys.sh passed"
else
  fail "test-role-keys.sh — one or more checks failed (run ./tests/test-role-keys.sh for details)"
fi

# ════════════════════════════════════════════════
section "Doctor — test-doctor.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-doctor.sh" >/dev/null 2>&1; then
  pass "test-doctor.sh passed"
else
  fail "test-doctor.sh — one or more checks failed (run ./tests/test-doctor.sh for details)"
fi

# ════════════════════════════════════════════════
section "Brew drift — test-brew-drift.sh"
# ════════════════════════════════════════════════

if bash "$SCRIPT_DIR/tests/test-brew-drift.sh" >/dev/null 2>&1; then
  pass "test-brew-drift.sh passed"
else
  fail "test-brew-drift.sh — one or more checks failed (run ./tests/test-brew-drift.sh for details)"
fi

# ════════════════════════════════════════════════
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d  warnings: %d\n" "$PASS" "$FAIL" "$WARN"
echo "────────────────────────────────"
echo ""

[ "$FAIL" -eq 0 ]
