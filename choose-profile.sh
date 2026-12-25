#!/usr/bin/env bash
# ============================================================================
# choose-profile.sh — pick a colour set and a style, and install them
#
# Copies config files locally (no symlinks) so each user can freely edit
# their own copy without touching the repo.
# Usage:
#   ./choose-profile.sh                        # picker: colours, then style
#   ./choose-profile.sh streetpunk matrix      # install directly
#   ./choose-profile.sh velvet                 # an old profile name still works
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/platform.sh
. "$SCRIPT_DIR/scripts/lib/platform.sh"
# shellcheck source=scripts/lib/backup.sh
. "$SCRIPT_DIR/scripts/lib/backup.sh"
# shellcheck source=scripts/lib/zshrc-roles.sh
. "$SCRIPT_DIR/scripts/lib/zshrc-roles.sh"
# shellcheck source=scripts/lib/themes.sh
. "$SCRIPT_DIR/scripts/lib/themes.sh"
# shellcheck source=scripts/lib/theme-picker.sh
. "$SCRIPT_DIR/scripts/lib/theme-picker.sh"
STATE_FILE="$HOME/.config/dotfiles/state"
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
declare -a INSTALLED=()   # "dst|src" for every file install_file writes

# ── Colors ───────────────────────────────────────────────────────────────────
BOLD='\033[1m'
DIM='\033[2m'
PURPLE='\033[38;2;105;48;122m'
LAVENDER='\033[38;2;239;220;249m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
RESET='\033[0m'

info()    { echo -e "  ${LAVENDER}${1}${RESET}"; }
success() { echo -e "  ${GREEN}✓${RESET}  ${1}"; }
warn()    { echo -e "  ${YELLOW}!${RESET}  ${1}"; }
error()   { echo -e "  ${RED}✗${RESET}  ${1}" >&2; }
header()  { echo -e "\n${BOLD}${PURPLE}${1}${RESET}"; }

# ── Helper: prompt engine of the installed theme ──────────────────────────────
current_engine() {
  if [ "$(theme_get "$STATE_FILE" profile)" = catppuccin ]; then echo powerlevel10k; return; fi
  local current; current="$(theme_current "$STATE_FILE")"
  [ -n "$current" ] || return 0
  theme_style_get "$SCRIPT_DIR" "${current#* }" engine
}

# ── Helper: write state hash file ────────────────────────────────────────────
write_state() {
  local theme="$1"
  local state_dir="$HOME/.config/dotfiles"
  mkdir -p "$state_dir"
  {
    echo "theme=$theme"
    echo "timestamp=$(date -u +%Y-%m-%dT%H:%M:%S)"
    # hash of the repo content applied to each destination (update.sh's baseline)
    local entry
    for entry in ${INSTALLED[@]+"${INSTALLED[@]}"}; do
      echo "${entry%%|*}=$(shasum -a 256 "${entry#*|}" | awk '{print "sha256:"$1}')"
    done
  } > "$state_dir/state"
}

# ── Helper: back up a file if it exists ──────────────────────────────────────
backup_if_exists() {
  local target="$1"
  if [ -e "$target" ] || [ -L "$target" ]; then
    local backup; backup="$(backup_path "$target" "$TIMESTAMP")"
    mv "$target" "$backup"
    warn "backed up existing $(basename "$target") → $backup"
  fi
}

# ── Helper: copy a file, creating parent dirs ─────────────────────────────────
install_file() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  backup_if_exists "$dst"
  cp "$src" "$dst"
  INSTALLED+=("$dst|$src")
  success "installed $(basename "$dst")"
}

# ── Helper: make sure the prompt engine is installed ─────────────────────────
ensure_engine() {
  case "$1" in
    oh-my-posh)
      command -v oh-my-posh >/dev/null 2>&1 && return 0
      warn "oh-my-posh not found"
      if command -v brew >/dev/null 2>&1; then
        info "Installing oh-my-posh via Homebrew..."
        brew install jandedobbeleer/oh-my-posh/oh-my-posh
      elif command -v apt-get >/dev/null 2>&1 || command -v dnf >/dev/null 2>&1; then
        info "Installing oh-my-posh via official script..."
        curl -s https://ohmyposh.dev/install.sh | bash -s -- -d ~/.local/bin
      else
        echo "Warning: oh-my-posh not installed — install manually"
      fi
      ;;
  esac
}

# ── tmux theme ───────────────────────────────────────────────────────────────
# Reload a running tmux so the theme shows now. Never fails the install.
reload_tmux() {
  command -v tmux >/dev/null 2>&1 || return 0
  [ -f "$HOME/.tmux.conf" ] || return 0
  tmux list-sessions >/dev/null 2>&1 || return 0
  if tmux source-file "$HOME/.tmux.conf" >/dev/null 2>&1; then
    info "reloaded the running tmux"
  else
    warn "could not reload tmux — press Ctrl+a then r"
  fi
}

# ~/.tmux.conf.local loads last, so colours written there win over a theme
warn_local_tmux_colours() {
  grep -qE '^[^#]*status-(left|right|style)[^-].*(bg|fg)=#' "$HOME/.tmux.conf.local" 2>/dev/null || return 0
  warn "~/.tmux.conf.local sets its own status bar colours, which override this theme"
  warn "  rewrite it with ./setup/tmux-config.sh, or remove those lines"
}

# ── Install a theme ───────────────────────────────────────────────────────────
install_theme() {
  local colour="$1" style="$2"
  local engine prev_engine files kind src rel label old
  engine="$(theme_style_get "$SCRIPT_DIR" "$style" engine)"
  prev_engine="$(current_engine)"

  header "Installing: $colour colours, $style style"

  # Build everything first: a broken theme must not move or write any file
  GEN_DIR="$(mktemp -d)"
  trap 'rm -rf "$GEN_DIR"' EXIT
  if ! files="$(theme_files "$SCRIPT_DIR" "$colour" "$style" "$GEN_DIR")"; then
    error "Nothing was changed."
    exit 1
  fi

  ensure_engine "$engine"

  while IFS='|' read -r kind src rel label; do
    if ! profile_wants "$kind"; then
      if [ "$kind" = iterm ]; then warn "iTerm2 not detected — skipping iTerm2 profile"
      else warn "$kind not detected — skipping $label"; fi
      continue
    fi
    install_file "$src" "$HOME/$rel"
  done <<< "$files"
  while IFS='|' read -r old src; do
    [ -n "$old" ] && warn "moved the old $(basename "$old") → $src"
  done <<< "$(theme_retire_old_iterm "$TIMESTAMP")"
  reload_tmux
  warn_local_tmux_colours

  write_state "$colour $style"
  _post_install "$colour $style" "$engine" "$prev_engine"
}

# ── Post-install message ──────────────────────────────────────────────────────
# Args: theme  engine  prev_engine
_post_install() {
  local name="$1" engine="$2" prev_engine="${3:-}"

  echo ""
  echo -e "${BOLD}${GREEN}Theme '${name}' installed.${RESET}"
  echo ""
  echo "  Next steps:"
  if [ -n "$prev_engine" ] && [ "$prev_engine" != "$engine" ]; then
    # Engine changed — source won't clear the old engine's hooks in this session
    echo "    1.  Open a new terminal  ← required when switching prompt engines"
    echo -e "        ${DIM}(source ~/.zshrc won't fully unload ${prev_engine/powerlevel10k/p10k})${RESET}"
  else
    echo "    1.  source ~/.zshrc   (or open a new terminal)"
  fi
  echo "    2.  Restart open Neovim windows; in kitty press Ctrl+Shift+F5"
  if [ -f "$HOME/Library/Application Support/iTerm2/DynamicProfiles/dotfiles.json" ]; then
    echo "    3.  Once only: in iTerm2 → Settings → Profiles, set 'Dotfiles' as default"
  fi
  echo ""
  echo "  Your config files are local copies — edit them freely:"
  echo "    ~/.zshrc"
  [ "$engine" = oh-my-posh ] && echo "    ~/oh-my-posh/dotfiles.omp.json"
  echo ""
}

# ── Dispatch ──────────────────────────────────────────────────────────────────
run_theme() {
  # Installing replaces ~/.zshrc, so carry applied roles over
  local role_blocks
  role_blocks="$(extract_role_blocks "$HOME/.zshrc")" || true

  install_theme "$1" "$2"

  # Appended after write_state: a ~/.zshrc with roles then differs from the
  # recorded baseline, so update.sh never overwrites it without asking
  if [ -n "$role_blocks" ]; then
    printf '%s\n' "$role_blocks" >> "$HOME/.zshrc"
    success "kept applied roles in ~/.zshrc"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────
main() {
  local pair current colour="" style=""
  if [ $# -gt 0 ]; then
    pair="$(theme_resolve "$SCRIPT_DIR" "$@")" || exit 1
  else
    if [ ! -t 0 ] && [ "${DOTFILES_PICKER:-}" != menu ]; then
      error "No terminal for the picker. Use: ./choose-profile.sh <colours> <style>"
      exit 1
    fi
    current="$(theme_current "$STATE_FILE")"
    if [ -n "$current" ]; then colour="${current% *}"; style="${current#* }"; fi
    if ! pick_theme "$SCRIPT_DIR" "$colour" "$style"; then
      echo "Nothing changed."
      exit 0
    fi
    pair="$PICKED_COLOUR $PICKED_STYLE"
  fi
  run_theme "${pair% *}" "${pair#* }"
}

main "$@"
