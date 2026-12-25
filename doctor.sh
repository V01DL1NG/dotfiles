#!/usr/bin/env bash
# ============================================================================
# doctor.sh — dotfiles health check
#
# Usage:
#   ./doctor.sh                  every check
#   ./doctor.sh --quiet          only warnings and failures
#   ./doctor.sh --only tmux,git  only those sections (--list names them)
#   ./doctor.sh --list           the section names
#
# Ends with the commands that fix what it found.
# Exit code 1 if any checks fail.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091  # platform.sh not passed as input
. "$SCRIPT_DIR/scripts/lib/platform.sh"
# shellcheck source=scripts/lib/themes.sh
. "$SCRIPT_DIR/scripts/lib/themes.sh"
# shellcheck source=scripts/lib/layout.sh
. "$SCRIPT_DIR/scripts/lib/layout.sh"
# shellcheck source=scripts/lib/brew-drift.sh
. "$SCRIPT_DIR/scripts/lib/brew-drift.sh"

# ── Colors ────────────────────────────────────────────────────────────────────
BOLD='\033[1m'
DIM='\033[2m'
PURPLE='\033[38;2;105;48;122m'
LAVENDER='\033[38;2;239;220;249m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
RESET='\033[0m'

QUIET=0
ONLY=""
PENDING_HEADER=""

define_output() {
  info()    { [ "$QUIET" = 1 ] || echo -e "  ${LAVENDER}${1}${RESET}"; }
  success() { echo -e "  ${GREEN}✓${RESET}  ${1}"; }
  warn()    { echo -e "  ${YELLOW}!${RESET}  ${1}"; }
  error()   { echo -e "  ${RED}✗${RESET}  ${1}"; }

  header() {
    # --quiet prints a section's name only when something in it needs attention
    if [ "$QUIET" = 1 ]; then PENDING_HEADER="$1"; return; fi
    echo -e "\n${BOLD}${PURPLE}${1}${RESET}"
  }
  show_header() {
    [ -n "$PENDING_HEADER" ] || return 0
    echo -e "\n${BOLD}${PURPLE}${PENDING_HEADER}${RESET}"
    PENDING_HEADER=""
  }
}
define_output

# ── Counters ──────────────────────────────────────────────────────────────────
PASS=0
WARN=0
FAIL=0
HINTS=""

# hint <message> — keep the part after " — " (the command) for the list at the end
hint() {
  local h="${1#* — }"
  [ "$h" != "$1" ] || return 0
  h="${h#run: }"; h="${h#run }"; h="${h%% (*}"
  case "$HINTS" in *$'\n'"$h"$'\n'*) return 0 ;; esac
  HINTS="$HINTS$h"$'\n'
}

pass() { [ "$QUIET" = 1 ] || success "$1"; (( PASS++ )) || true; }
warn_count() { show_header; warn "$1"; (( WARN++ )) || true; hint "$1"; }
fail() { show_header; error "$1"; (( FAIL++ )) || true; hint "$1"; }

# ── Banner ────────────────────────────────────────────────────────────────────
banner() {
  echo ""
  echo -e "${BOLD}${PURPLE}╔══════════════════════════════════════════════════╗${RESET}"
  echo -e "${BOLD}${PURPLE}║           Dotfiles Doctor                        ║${RESET}"
  echo -e "${BOLD}${PURPLE}╚══════════════════════════════════════════════════╝${RESET}"
  echo ""
}

# ── Section: Homebrew ─────────────────────────────────────────────────────────
section_brew() {
  # Homebrew is macOS-only (or optional on Linux — skip check entirely on Linux)
  [ "$DOTFILES_OS" != "macos" ] && return

  header "Homebrew"

  if command -v brew >/dev/null 2>&1; then
    pass "brew found: $(brew --version | head -1)"
  else
    fail "brew not found — install from https://brew.sh"
  fi
}

# ── Section: Prompt engine ────────────────────────────────────────────────────
section_prompt() {
  header "Shell Prompt"

  local zshrc="$HOME/.zshrc"
  local engine="unknown"

  # The recorded theme's style says which engine it uses. Without a record (for
  # example after installing a container), guess from ~/.zshrc.
  local state="$HOME/.config/dotfiles/state" current="" recorded=""
  local theme_file="$HOME/oh-my-posh/dotfiles.omp.json" old=""
  current="$(theme_current "$state")"
  old="$(theme_get "$state" profile)"
  if [ -n "$old" ] && [ -z "$(theme_get "$state" theme)" ]; then
    warn_count "set up before colour sets (profile=$old) — run ./update.sh"
    if [ "$old" = catppuccin ]; then recorded="powerlevel10k"
    elif [ "$old" != minimal ]; then theme_file="$HOME/oh-my-posh/$old.omp.json"; fi
  elif [ -n "$current" ]; then
    if theme_colour_exists "$SCRIPT_DIR" "${current% *}" && theme_style_exists "$SCRIPT_DIR" "${current#* }"; then
      recorded="$(theme_style_get "$SCRIPT_DIR" "${current#* }" engine)"
    else
      fail "recorded theme not found: $current — run ./choose-profile.sh"
    fi
  fi

  if [ -n "$recorded" ]; then
    engine="$recorded"
  elif [ -f "$zshrc" ]; then
    if grep -q 'powerlevel10k' "$zshrc" 2>/dev/null; then
      engine="powerlevel10k"
    elif grep -q 'oh-my-posh' "$zshrc" 2>/dev/null; then
      engine="oh-my-posh"
    elif grep -q 'PROMPT=' "$zshrc" 2>/dev/null; then
      engine="plain"
    fi
  fi

  info "Detected prompt engine: ${engine}"

  case "$engine" in
    oh-my-posh)
      if [ "$DOTFILES_OS" = "linux-server" ]; then
        warn_count "oh-my-posh check skipped on linux-server (GUI/prompt tools not expected)"
      else
        if command -v oh-my-posh >/dev/null 2>&1; then
          pass "oh-my-posh binary found: $(oh-my-posh --version 2>/dev/null | head -1)"
        else
          if [ "$DOTFILES_OS" = "macos" ]; then
            fail "oh-my-posh binary not found (brew install jandedobbeleer/oh-my-posh/oh-my-posh)"
          else
            fail "oh-my-posh binary not found (curl -s https://ohmyposh.dev/install.sh | bash -s -- -d ~/.local/bin)"
          fi
        fi
        if [ -f "$theme_file" ]; then
          pass "theme file found: $theme_file"
        else
          fail "theme file missing: $theme_file"
        fi
      fi
      ;;
    powerlevel10k)
      if [ "$DOTFILES_OS" = "linux-server" ]; then
        warn_count "powerlevel10k check skipped on linux-server (GUI/prompt tools not expected)"
      else
        local p10k_theme
        if [ "$DOTFILES_OS" = "macos" ]; then
          p10k_theme="/opt/homebrew/share/powerlevel10k/powerlevel10k.zsh-theme"
        else
          p10k_theme="/usr/share/zsh-theme-powerlevel10k/powerlevel10k.zsh-theme"
        fi
        if [ -f "$p10k_theme" ]; then
          pass "powerlevel10k theme found: $p10k_theme"
        else
          if [ "$DOTFILES_OS" = "macos" ]; then
            fail "powerlevel10k theme not found: $p10k_theme (brew install powerlevel10k)"
          else
            fail "powerlevel10k theme not found: $p10k_theme (install manually — see https://github.com/romkatv/powerlevel10k)"
          fi
        fi
        local p10k_cfg="$HOME/.p10k.zsh"
        if [ -f "$p10k_cfg" ]; then
          pass "p10k config found: $p10k_cfg"
        else
          fail "p10k config missing: $p10k_cfg (run: p10k configure)"
        fi
      fi
      ;;
    plain)
      pass "Plain PROMPT= detected in .zshrc"
      ;;
    *)
      warn_count "Could not detect prompt engine in $zshrc"
      ;;
  esac
}

# ── Section: CLI tools ────────────────────────────────────────────────────────
section_tools() {
  header "CLI Tools"

  local tools=(fzf fd bat eza lazygit btop zoxide atuin direnv)

  for tool in "${tools[@]}"; do
    if command -v "$tool" >/dev/null 2>&1; then
      pass "$tool"
    else
      local pkg_name
      pkg_name="$(pkg "$tool")"
      if [ -n "$pkg_name" ]; then
        fail "$tool not found (Install with: $PKG_INSTALL $pkg_name)"
      else
        fail "$tool not found (no package available via $PKG_MGR — install manually)"
      fi
    fi
  done

  # delta is shipped as 'git-delta' in most package managers but the binary is `delta`
  if command -v delta >/dev/null 2>&1; then
    pass "delta"
  else
    local delta_pkg
    delta_pkg="$(pkg delta)"
    if [ -n "$delta_pkg" ]; then
      fail "delta not found (Install with: $PKG_INSTALL $delta_pkg)"
    else
      fail "delta not found (no package available via $PKG_MGR — install manually)"
    fi
  fi
}

# ── Section: Zsh plugins ──────────────────────────────────────────────────────
section_plugins() {
  header "Zsh Plugins"

  # Each entry is "logical-name:pkg-name:relative-path-under-share"
  # We probe Homebrew paths first, then system paths (/usr/share).
  local plugin_specs=(
    "zsh-autosuggestions:zsh-autosuggestions:zsh-autosuggestions/zsh-autosuggestions.zsh"
    "zsh-syntax-highlighting:zsh-syntax-highlighting:zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
    "zsh-history-substring-search:zsh-history-substring-search:zsh-history-substring-search/zsh-history-substring-search.zsh"
  )

  for spec in "${plugin_specs[@]}"; do
    local logical pkg rel_path found_path
    logical="${spec%%:*}"
    pkg="${spec#*:}"; pkg="${pkg%%:*}"
    rel_path="${spec##*:}"
    found_path=""

    # Candidate directories: Homebrew (Intel + Apple Silicon) then system
    local candidates=(
      "/opt/homebrew/share/$rel_path"
      "/usr/local/share/$rel_path"
      "/usr/share/$rel_path"
    )

    for candidate in "${candidates[@]}"; do
      if [ -f "$candidate" ]; then
        found_path="$candidate"
        break
      fi
    done

    if [ -n "$found_path" ]; then
      pass "$logical ($found_path)"
    else
      fail "$logical not found (Install with: $PKG_INSTALL $pkg)"
    fi
  done
}

# ── Section: Config files ─────────────────────────────────────────────────────
section_configs() {
  header "Config Files"

  # $HOME/.zshrc — local copy is good; symlink is a warning; missing is a failure
  local zshrc="$HOME/.zshrc"
  if [ -L "$zshrc" ]; then
    warn_count "$HOME/.zshrc is still a symlink — run choose-profile.sh to install a local copy"
  elif [ -f "$zshrc" ]; then
    pass "$HOME/.zshrc (local copy)"
  else
    fail "$HOME/.zshrc is missing"
  fi

  # Remaining configs — symlink or regular file are both acceptable
  local configs=(
    "$HOME/.gitconfig"
    "$HOME/.tmux.conf"
    "$HOME/.config/nvim/init.lua"
  )

  for cfg in "${configs[@]}"; do
    local label="${cfg/$HOME/\~}"
    if [ -L "$cfg" ]; then
      pass "$label (symlink)"
    elif [ -f "$cfg" ]; then
      pass "$label (local copy)"
    else
      fail "$label is missing"
    fi
  done

  # A link left by the old folder layout may still pass the checks above
  local action from to
  while IFS=$'\t' read -r action from to; do
    case "$action" in
      move)     warn_count "old folder layout: $from needs to move to $to — run ./update.sh" ;;
      relink)   warn_count "old folder layout: $from needs to point at $to — run ./update.sh" ;;
      conflict) warn_count "old folder layout: both $from and $to exist — merge them into $to, remove $from, then run ./update.sh" ;;
      relative) warn_count "old folder layout: $from is a relative link — make $to lead to your file, remove $from, then run ./update.sh" ;;
    esac
  done <<<"$(layout_plan "$SCRIPT_DIR")"
}

# ── Section: Git identity ─────────────────────────────────────────────────────
section_git() {
  header "Git Identity"

  local git_name
  git_name="$(git config --global user.name 2>/dev/null || true)"
  if [ -n "$git_name" ]; then
    pass "user.name = $git_name"
  else
    warn_count "git config --global user.name is not set"
  fi

  local git_email
  git_email="$(git config --global user.email 2>/dev/null || true)"
  if [ -n "$git_email" ]; then
    pass "user.email = $git_email"
  else
    warn_count "git config --global user.email is not set"
  fi
}

# ── Section: Nerd Font ────────────────────────────────────────────────────────
section_font() {
  header "Nerd Font (FiraCode)"

  # the same check as font-config.sh, which also has the terminal checks below
  # shellcheck disable=SC1091  # font-config.sh not passed as input
  FONT_CONFIG_SOURCE_ONLY=1 . "$SCRIPT_DIR/setup/font-config.sh"
  define_output   # the script just loaded defines its own output helpers
  local font_found=false
  _font_file_present && font_found=true

  if [ "$font_found" = "true" ] && ! _font_registered; then
    warn_count "FiraCode Nerd Font is not registered with macOS — run: ./setup/font-config.sh"
    return 0
  fi
  if [ "$font_found" = "true" ]; then
    pass "FiraCode Nerd Font found"
  else
    warn_count "FiraCode Nerd Font not found — install with: brew install --cask font-fira-code-nerd-font"
    return 0
  fi

  # Terminal font config checks
  local status
  for terminal in ghostty kitty vscode; do
    status="$(detect_terminal_font_status "$terminal")"
    case "$status" in
      not_installed) ;;  # silently skip
      installed_configured)
        case "$terminal" in
          ghostty) pass "Ghostty: font configured" ;;
          kitty)   pass "Kitty: font configured" ;;
          vscode)  pass "VS Code: terminal font configured" ;;
        esac
        ;;
      installed_not_configured)
        case "$terminal" in
          ghostty) warn_count "Ghostty: installed but font not configured — run ./choose-profile.sh or ./setup/font-config.sh" ;;
          kitty)   warn_count "Kitty: installed but font not configured — run ./choose-profile.sh or ./setup/font-config.sh" ;;
          vscode)  warn_count "VS Code: terminal font not configured — run ./setup/font-config.sh" ;;
        esac
        ;;
    esac
  done

  if [ "$DOTFILES_OS" = "macos" ]; then
    status="$(detect_terminal_font_status iterm2)"
    case "$status" in
      not_installed) ;;
      installed_configured)     pass "iTerm2: font configured" ;;
      installed_not_configured) warn_count "iTerm2: installed but font not configured — run ./choose-profile.sh" ;;
    esac
  fi
}

# ── Section: iTerm2 ───────────────────────────────────────────────────────────
section_iterm2() {
  # iTerm2 is macOS-only
  [ "$DOTFILES_OS" != "macos" ] && return

  header "iTerm2 Dynamic Profiles"

  local iterm_profiles_dir="$HOME/Library/Application Support/iTerm2/DynamicProfiles"

  if [ -d "$iterm_profiles_dir" ]; then
    pass "DynamicProfiles directory exists"
    local stray
    for stray in "$iterm_profiles_dir"/*; do
      [ -e "$stray" ] || [ -L "$stray" ] || continue
      case "$stray" in
        *.json)
          if [ ! -e "$stray" ]; then
            warn_count "$(basename "$stray") in DynamicProfiles is a broken link — run ./choose-profile.sh or remove it"
          fi
          ;;
        *) warn_count "$(basename "$stray") in DynamicProfiles is not a .json file — iTerm2 may report duplicate profiles; move it out" ;;
      esac
    done
    if ls "$iterm_profiles_dir"/*.json >/dev/null 2>&1; then
      local count
      # shellcheck disable=SC2012  # ls is fine for counting .json files
      count="$(ls "$iterm_profiles_dir"/*.json 2>/dev/null | wc -l | tr -d ' ')"
      pass "$count .json profile(s) installed"
    else
      warn_count "No .json profiles found in DynamicProfiles — run choose-profile.sh to install"
    fi
  else
    warn_count "iTerm2 DynamicProfiles directory not found — is iTerm2 installed?"
  fi
}

# ── Section: macOS defaults ───────────────────────────────────────────────────
section_macos_defaults() {
  # macOS-only checks — skip on Linux
  [ "$DOTFILES_OS" != "macos" ] && return

  header "macOS System Defaults"

  # Check 1: Screenshots directory
  if [ -d "$HOME/Desktop/Screenshots" ]; then
    # shellcheck disable=SC2088  # ~ in display string is intentional
    pass "~/Desktop/Screenshots directory exists"
  else
    # shellcheck disable=SC2088
    warn_count "~/Desktop/Screenshots not found — run: ./setup/macos-defaults.sh"
  fi

  # Check 2: KeyRepeat — macOS default is 6; anything >= 6 means defaults not applied
  local key_repeat
  key_repeat="$(defaults read NSGlobalDomain KeyRepeat 2>/dev/null || echo 99)"
  if [ "$key_repeat" -lt 6 ] 2>/dev/null; then
    pass "KeyRepeat = $key_repeat (fast repeat configured)"
  else
    warn_count "KeyRepeat = $key_repeat (macOS default or higher) — run: ./setup/macos-defaults.sh"
  fi
}

# ── Section: Brewfile drift ───────────────────────────────────────────────────
section_brew_audit() {
  # macOS only — relies on brew
  [ "$DOTFILES_OS" != "macos" ] && return
  command -v brew >/dev/null 2>&1 || return

  header "Brewfile Drift"

  # the same comparison as scripts/brew-audit.sh (scripts/lib/brew-drift.sh)
  brew_drift "$SCRIPT_DIR"
  local untracked missing n
  untracked="$(printf '%s\n%s\n' "$DRIFT_UNTRACKED_FORMULAE" "$DRIFT_UNTRACKED_CASKS" | grep . || true)"
  missing="$(printf '%s\n%s\n' "$DRIFT_MISSING_FORMULAE" "$DRIFT_MISSING_CASKS" | grep . || true)"

  if [ -z "$untracked" ] && [ -z "$missing" ]; then
    pass "Brewfile in sync (no drift detected)"
  else
    if [ -n "$untracked" ]; then
      n="$(wc -l <<< "$untracked" | tr -d ' ')"
      warn_count "$n installed package(s) not in the Brewfile or a preset — run ./scripts/brew-audit.sh (review; add them, or --ignore what is personal)"
    fi
    if [ -n "$missing" ]; then
      n="$(wc -l <<< "$missing" | tr -d ' ')"
      warn_count "$n Brewfile package(s) not installed — run ./scripts/brew-audit.sh --install"
    fi
    if [ -n "$DRIFT_BOTH" ]; then
      warn_count "installed as both formula and cask: $(tr '\n' ' ' <<< "$DRIFT_BOTH")— keep one: brew uninstall NAME or brew uninstall --cask NAME"
    fi
  fi
}

# ── Section: Roles ────────────────────────────────────────────────────────────
section_roles() {
  header "Shell Roles"

  local zshrc="$HOME/.zshrc"
  local roles=(work personal server secrets ai dev keys)

  for role in "${roles[@]}"; do
    if [ -f "$zshrc" ] && grep -q "# <<< role:${role} >>>" "$zshrc" 2>/dev/null; then
      echo -e "  ${GREEN}●${RESET}  ${role} ${DIM}(active)${RESET}"
    else
      echo -e "  ${DIM}○  ${role} (inactive)${RESET}"
    fi
  done
}

# ── Section: Linux clipboard ──────────────────────────────────────────────────
section_linux_clipboard() {
  # Only run on Linux desktop
  [ "$DOTFILES_OS" != "linux-desktop" ] && return

  header "Clipboard Tool (Linux Desktop)"

  if command -v xclip >/dev/null 2>&1; then
    pass "xclip found"
  elif command -v xsel >/dev/null 2>&1; then
    pass "xsel found"
  else
    warn_count "Neither xclip nor xsel found — clipboard integration will not work (install xclip or xsel)"
  fi
}

# ── Section: Linux shell ───────────────────────────────────────────────────────
section_linux_shell() {
  # Only run on Linux (any tier)
  case "$DOTFILES_OS" in linux-*) ;; *) return ;; esac

  header "Linux Shell"

  # Check that zsh is the login shell
  local zsh_path
  zsh_path="$(command -v zsh 2>/dev/null || true)"
  if [ -z "$zsh_path" ]; then
    fail "zsh not found in PATH"
  elif [ "$SHELL" = "$zsh_path" ]; then
    pass "Login shell is zsh ($SHELL)"
  else
    warn_count "Login shell is $SHELL — expected zsh ($zsh_path). Run: chsh -s $zsh_path"
  fi

  # Check that package manager was detected
  if [ "$PKG_MGR" = "unknown" ]; then
    warn_count "Package manager not detected (PKG_MGR=unknown) — automatic installs will be skipped"
  else
    pass "Package manager: $PKG_MGR"
  fi
}

# ── Section: Linux server sanity ──────────────────────────────────────────────
section_linux_server() {
  # Only run on linux-server
  [ "$DOTFILES_OS" != "linux-server" ] && return

  header "Linux Server Sanity"

  if [ -n "${DISPLAY:-}" ]; then
    warn_count "\$DISPLAY is set ('$DISPLAY') on a headless server — SSH X-forwarding may cause unexpected behavior"
  else
    pass "\$DISPLAY not set (expected on headless server)"
  fi
}

# ── Summary ───────────────────────────────────────────────────────────────────
print_summary() {
  echo ""
  echo -e "${DIM}──────────────────────────────${RESET}"
  echo -e "  ${GREEN}${PASS} passed${RESET}  ${YELLOW}${WARN} warnings${RESET}  ${RED}${FAIL} failed${RESET}"
  if [ -n "$HINTS" ]; then
    echo ""
    echo -e "  ${BOLD}${LAVENDER}Fix:${RESET}"
    local h
    while IFS= read -r h; do
      [ -n "$h" ] && echo -e "    ${LAVENDER}${h}${RESET}"
    done <<< "$HINTS"
  fi
  echo ""
}

# ── Main ──────────────────────────────────────────────────────────────────────
# ── Section: Rectangle ────────────────────────────────────────────────────────
section_rectangle() {
  [ "$DOTFILES_OS" != "macos" ] && return

  header "Rectangle (window shortcuts)"

  if [ ! -d "${DOTFILES_RECTANGLE_APP:-/Applications/Rectangle.app}" ]; then
    warn_count "Rectangle not installed — brew install --cask rectangle"
    return
  fi
  pass "Rectangle installed"
  if [ "$(defaults read com.knollsoft.Rectangle launchOnLogin 2>/dev/null || true)" = 1 ]; then
    pass "set to open at login"
  else
    warn_count "not set to open at login — run: ./setup/rectangle-config.sh"
  fi
}

# ── Section: Karabiner ────────────────────────────────────────────────────────
section_karabiner() {
  [ "$DOTFILES_OS" != "macos" ] && return

  header "Karabiner-Elements"

  if [ ! -d "${DOTFILES_KARABINER_APP:-/Applications/Karabiner-Elements.app}" ]; then
    warn_count "Karabiner-Elements not installed — brew install --cask karabiner-elements"
    return
  fi
  pass "Karabiner-Elements installed"
  if [ "$(readlink "$HOME/.config/karabiner" 2>/dev/null || true)" = "$SCRIPT_DIR/config/karabiner" ]; then
    pass "config linked to the repo"
  else
    warn_count "config not linked to the repo — run: ./setup/karabiner-config.sh"
  fi
}

# ── Section: tmux ─────────────────────────────────────────────────────────────
# The config on disk, and the tmux that is running now, can differ: a binding added by
# an update does nothing until the server reloads it.
section_tmux() {
  command -v tmux >/dev/null 2>&1 || return 0   # a missing tmux is reported under CLI Tools

  header "tmux"

  local conf="$HOME/.tmux.conf" link=""
  if [ -L "$conf" ]; then link="$(readlink "$conf")"; fi
  case "$link" in
    */config/tmux.conf) [ -e "$conf" ] || link="" ;;   # a link to a checkout that is gone
    *) link="" ;;
  esac
  if [ -n "$link" ]; then
    pass "~/.tmux.conf is linked to a dotfiles checkout"
  elif [ -e "$conf" ]; then
    warn_count "~/.tmux.conf is not linked to the repo's config — run: ./setup/tmux-config.sh"
  else
    warn_count "~/.tmux.conf is missing — run: ./setup/tmux-config.sh"
    return 0
  fi

  # parse only, on a throwaway server: the running one is never touched
  local sock="dotfiles-doctor-$$" out rc=0
  out="$(tmux -L "$sock" -f /dev/null start-server \; source-file -n "$conf" 2>&1)" || rc=$?
  tmux -L "$sock" kill-server >/dev/null 2>&1 || true
  if [ "$rc" -eq 0 ]; then
    pass "the config parses"
  elif grep -qiE 'unknown flag|usage' <<<"$out"; then
    :   # this tmux cannot parse without running; nothing to say
  else
    fail "the config has an error: $(head -n 1 <<<"$out" | cut -c1-100) — run: tmux source-file ~/.tmux.conf"
  fi

  # a running server: has it loaded the config as it is now? The config stamps the time it
  # was loaded (@dotfiles_loaded_at); an older config does not, so the server's start counts
  local started changed
  started="$(tmux display-message -p '#{start_time}' 2>/dev/null || true)"
  case "$started" in ''|*[!0-9]*) info "tmux is not running; the config loads at the next start"; return 0 ;; esac
  local loaded
  loaded="$(tmux show-option -gqv @dotfiles_loaded_at 2>/dev/null || true)"
  case "$loaded" in ''|*[!0-9]*) ;; *) started="$loaded" ;; esac
  if [ "$DOTFILES_OS" = "macos" ]; then
    changed="$(stat -L -f %m "$conf" 2>/dev/null || echo 0)"
  else
    changed="$(stat -L -c %Y "$conf" 2>/dev/null || echo 0)"
  fi
  if [ "$changed" -gt "$started" ]; then
    warn_count "the running tmux has not loaded the current config — run: tmux source-file ~/.tmux.conf"
  else
    pass "the running tmux has loaded the current config"
  fi

  # the media player key must open mmm once mmm is installed
  if [ -x "$HOME/.local/bin/mmm" ]; then
    local key
    key="$(tmux list-keys -T prefix 2>/dev/null | grep -E '^bind-key[[:space:]]+-T prefix[[:space:]]+P[[:space:]]' || true)"
    if [ -z "$key" ]; then
      :
    elif grep -q 'mmm' <<<"$key"; then
      pass "prefix P opens the media player (mmm)"
    else
      warn_count "prefix P still runs an older binding — run: tmux source-file ~/.tmux.conf"
    fi
  fi
}

# ── Section: ff and Spotify ───────────────────────────────────────────────────
# both are optional, so anything missing is a warning
section_ff_spotify() {
  [ "$DOTFILES_OS" != "macos" ] && return

  header "ff and Spotify"

  local tool
  if grep -qE '^[[:space:]]*alias[[:space:]]+ff=.*config/fastfetch/ff\.sh' "$HOME/.zshrc_local" 2>/dev/null; then
    pass "ff alias set"
  else
    warn_count "ff alias not set — run: ./setup/fastfetch-config.sh"
  fi
  for tool in fastfetch spotify_player jq fzf; do
    if command -v "$tool" >/dev/null 2>&1; then
      pass "$tool found"
    else
      case "$tool" in
        fastfetch) warn_count "$tool not found — run: ./setup/fastfetch-config.sh" ;;
        fzf)       warn_count "$tool not found — run: ./setup/tools-config.sh" ;;
        *)         warn_count "$tool not found — run: ./setup/spotify-config.sh" ;;
      esac
    fi
  done
  if [ -x "$HOME/.local/bin/mmm" ]; then
    pass "media player (mmm) installed"
  else
    warn_count "media player not installed — run: ./update.sh add player"
  fi
  # only whether the sign-in files are there; they are never read
  if [ -s "$HOME/.cache/spotify-player/credentials.json" ] \
     && compgen -G "$HOME/.cache/spotify-player/*_token.json" >/dev/null; then
    pass "Spotify sign-in saved"
  else
    warn_count "not signed in to Spotify — run: ./setup/spotify-config.sh"
  fi
  if [ -d /Applications/Spotify.app ] || [ -d "$HOME/Applications/Spotify.app" ]; then
    pass "Spotify app installed"
  else
    warn_count "Spotify app not found — run: brew install --cask spotify"
  fi
}

# name|function — the names --only and --list use
SECTIONS="brew|section_brew
prompt|section_prompt
tools|section_tools
plugins|section_plugins
configs|section_configs
git|section_git
font|section_font
iterm2|section_iterm2
macos|section_macos_defaults
rectangle|section_rectangle
karabiner|section_karabiner
tmux|section_tmux
media|section_ff_spotify
drift|section_brew_audit
roles|section_roles
linux-shell|section_linux_shell
linux-clipboard|section_linux_clipboard
linux-server|section_linux_server"

usage() {
  sed -n '3,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      -q|--quiet) QUIET=1; shift ;;
      --only)
        [ $# -ge 2 ] || { echo "doctor: --only needs section names (see --list)" >&2; exit 2; }
        ONLY="$2"; shift 2 ;;
      --list) cut -d'|' -f1 <<<"$SECTIONS"; exit 0 ;;
      -h|--help) usage; exit 0 ;;
      *) echo "doctor: unknown option: $1 (see --help)" >&2; exit 2 ;;
    esac
  done
  # every name given to --only must exist
  local n
  if [ -n "$ONLY" ]; then
    for n in ${ONLY//,/ }; do
      grep -q "^$n|" <<<"$SECTIONS" || { echo "doctor: no section named '$n' (see --list)" >&2; exit 2; }
    done
  fi
}

wanted() { [ -z "$ONLY" ] || case ",$ONLY," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }

main() {
  local name fn
  [ "$QUIET" = 1 ] || banner
  while IFS='|' read -r name fn; do
    if wanted "$name"; then "$fn"; fi
  done <<< "$SECTIONS"
  print_summary

  if [ "$FAIL" -gt 0 ]; then
    exit 1
  fi
}

parse_args "$@"
main
