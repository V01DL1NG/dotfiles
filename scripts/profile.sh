#!/usr/bin/env bash
# ============================================================================
# profile.sh — profile container manager
#
# Commands:
#   export [--name NAME] [--desc DESC] [-o FILE]  snapshot live configs
#   pack   <colours> <style> [--name NAME] [-o FILE] pack a theme
#   import <container.sh>                         install a container
#   info   <container.sh>                         show what a container holds
#   list                                          list colour sets and styles
#
# Container format:
#   A self-contained .profile.sh script with base64-embedded files.
#   Without this repo, "bash the-file.profile.sh" installs it, which runs the
#   file. The commands here never run a container: they read it as data
#   (scripts/lib/container.sh).
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck disable=SC1091  # platform.sh not passed as input
. "$REPO_ROOT/scripts/lib/platform.sh"
# shellcheck source=scripts/lib/themes.sh
. "$REPO_ROOT/scripts/lib/themes.sh"
# shellcheck source=scripts/lib/backup.sh
. "$REPO_ROOT/scripts/lib/backup.sh"
# shellcheck source=scripts/lib/container.sh
. "$REPO_ROOT/scripts/lib/container.sh"

# ── Colors ───────────────────────────────────────────────────────────────────
BOLD='\033[1m'; DIM='\033[2m'
PURPLE='\033[38;2;105;48;122m'; LAVENDER='\033[38;2;239;220;249m'
GREEN='\033[0;32m'; YELLOW='\033[0;33m'; RED='\033[0;31m'; RESET='\033[0m'

# The text is printed as it is: it can come from a container, and "echo -e" would
# turn a backslash in it into a terminal control code
info()    { printf '  %b%s%b\n' "$LAVENDER" "$1" "$RESET"; }
success() { printf '  %b✓%b  %s\n' "$GREEN" "$RESET" "$1"; }
warn()    { printf '  %b!%b  %s\n' "$YELLOW" "$RESET" "$1"; }
error()   { printf '  %b✗%b  %s\n' "$RED" "$RESET" "$1" >&2; }
header()  { printf '\n%b%s%b\n' "$BOLD$PURPLE" "$1" "$RESET"; }

usage() {
  echo ""
  echo -e "${BOLD}profile.sh${RESET} — profile container manager"
  echo ""
  echo "  Commands:"
  printf "    %-45s %s\n" "export [--name NAME] [--desc DESC] [-o FILE]"  "snapshot live ~/.zshrc + theme files"
  printf "    %-45s %s\n" "pack <colours> <style> [--name NAME] [-o FILE]"   "pack a theme into a container"
  printf "    %-45s %s\n" "patch <colours> <style> [--files KEYS] [-o FILE]" "pack only specific files (zshrc,kitty,nvim…)"
  printf "    %-45s %s\n" "import <container.sh>"                          "install a container (copies files locally)"
  printf "    %-45s %s\n" "info <container.sh>"                            "show what is in a container (never runs it)"
  printf "    %-45s %s\n" "diff <container.sh> [other.sh]"                 "diff container vs live files (or vs another)"
  printf "    %-45s %s\n" "rollback [--list]"                              "restore the most recent backup set"
  printf "    %-45s %s\n" "push <container.sh> [--public]"                 "upload to a secret GitHub Gist (needs gh CLI)"
  printf "    %-45s %s\n" "fetch <gist-url>"                               "download + preview + install from a Gist URL"
  printf "    %-45s %s\n" "list"                                            "list colour sets and styles"
  echo ""
  echo "  Examples:"
  echo "    ./scripts/profile.sh export --name 'My Setup' -o my-setup.profile.sh"
  echo "    ./scripts/profile.sh pack catppuccin slabs -o catppuccin.profile.sh"
  echo "    ./scripts/profile.sh patch velvet slabs --files ghostty,kitty -o terminal.profile.sh"
  echo "    ./scripts/profile.sh push velvet.profile.sh"
  echo "    ./scripts/profile.sh fetch https://gist.github.com/user/abc123"
  echo "    ./scripts/profile.sh diff velvet.profile.sh"
  echo "    ./scripts/profile.sh rollback"
  echo "    ./scripts/profile.sh import velvet.profile.sh"
  echo "    ./scripts/profile.sh info velvet.profile.sh"
  echo ""
}

# ── Helpers ───────────────────────────────────────────────────────────────────

# Detect prompt engine from a zshrc file
detect_engine() {
  local zshrc="$1"
  if grep -q 'powerlevel10k' "$zshrc" 2>/dev/null; then
    echo "powerlevel10k"
  elif grep -q 'oh-my-posh' "$zshrc" 2>/dev/null; then
    echo "oh-my-posh"
  elif grep -q '^PROMPT=' "$zshrc" 2>/dev/null; then
    echo "plain"
  else
    echo "unknown"
  fi
}

# Encode a file as single-line base64
b64_file() {
  base64 < "$1" | tr -d '\n'
}

# Slugify a string for use as a filename
slugify() {
  echo "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed 's/[^a-z0-9]/-/g' \
    | sed 's/--*/-/g' \
    | sed 's/^-//; s/-$//'
}

# take_theme <arg> [arg] — set PACK_COLOUR, PACK_STYLE and PACK_SHIFT (how many
# arguments named the theme: "<colours> <style>" or an old profile name)
take_theme() {
  local pair
  PACK_SHIFT=1
  case "${2:-}" in
    ''|-*) pair="$(theme_resolve "$REPO_ROOT" "$1")" || exit 1 ;;
    *)     pair="$(theme_resolve "$REPO_ROOT" "$1" "$2")" || exit 1; PACK_SHIFT=2 ;;
  esac
  PACK_COLOUR="${pair% *}"; PACK_STYLE="${pair#* }"
}

# build_theme_files — set THEME_FILE_LIST to the installer's file list, built in
# a temp directory that is removed on exit
build_theme_files() {
  GEN_DIR="$(mktemp -d)"
  trap 'rm -rf "$GEN_DIR"' EXIT
  THEME_FILE_LIST="$(theme_files "$REPO_ROOT" "$PACK_COLOUR" "$PACK_STYLE" "$GEN_DIR")" || exit 1
}

# Tools a container must ensure before installing a style
style_tools() {
  [ "$(theme_style_get "$REPO_ROOT" "$1" engine)" = oh-my-posh ] && echo oh-my-posh
  return 0
}

# ── Container generator ───────────────────────────────────────────────────────
# Writes a self-contained, self-installing container script to $output.
# file_entries[] format: "destination_shell_expression|base64content"
# e.g.: '$HOME/.zshrc|dGVzdA=='
generate_container() {
  local name="$1"
  local desc="$2"
  local base="$3"
  local tools="$4"
  local output="$5"
  shift 5
  # Remaining args are file entries (may be zero)
  local -a file_entries=()
  while [[ $# -gt 0 ]]; do
    file_entries+=("$1")
    shift
  done

  local created
  created="$(date +%Y-%m-%d)"

  # a new line in a header comment would start a line of code
  name="$(printf '%s' "$name" | tr '\n\r\t' '   ' | container_clean)"
  desc="$(printf '%s' "$desc" | tr '\n\r\t' '   ' | container_clean)"

  # Write the container file
  {
    # ── Shebang + header comment ─────────────────────────────────────────────
    printf '#!/usr/bin/env bash\n'
    printf '# ┌───────────────────────────────────────────────────────────────────────┐\n'
    printf '# │  Profile Container                                                    │\n'
    printf '# └───────────────────────────────────────────────────────────────────────┘\n'
    printf '# Name:     %s\n' "$name"
    printf '# Desc:     %s\n' "$desc"
    printf '# Base:     %s\n' "$base"
    printf '# Created:  %s\n' "$created"
    printf '# Tools:    %s\n' "$tools"
    printf '#\n'
    printf '# This file is a program. Running it with bash runs whatever is in it, so do\n'
    printf '# that only if you trust who sent it. "profile.sh info" and "profile.sh import"\n'
    printf '# (from the dotfiles repo) read it without running it.\n'
    printf '# Usage:\n'
    # shellcheck disable=SC2094  # basename uses string, not file contents
    printf '#   bash %s              — install (copies files locally, no symlinks)\n' "$(basename "$output")"
    # shellcheck disable=SC2094
    printf '#   bash %s --info      — show metadata without installing\n' "$(basename "$output")"
    printf '\n'

    # ── Metadata variables ───────────────────────────────────────────────────
    printf '_PROFILE_NAME=%s\n' "$(printf '%q' "$name")"
    printf '_PROFILE_DESC=%s\n' "$(printf '%q' "$desc")"
    printf '_PROFILE_BASE=%s\n' "$(printf '%q' "$base")"
    printf '_PROFILE_CREATED=%s\n' "$(printf '%q' "$created")"
    printf '_PROFILE_TOOLS=%s\n' "$(printf '%q' "$tools")"
    printf '\n'
 
    # ── Embedded files ───────────────────────────────────────────────────────
    printf '# Files: destination (shell expression)|base64-encoded content\n'
    printf '_FILES=(\n'
    for entry in ${file_entries[@]+"${file_entries[@]}"}; do
      # Wrap in single quotes; base64 chars are safe (A-Za-z0-9+/=), no escaping needed
      printf "  '%s'\n" "$entry"
    done
    printf ')\n'
    printf '\n'

    # ── Embedded install logic ───────────────────────────────────────────────
    # Single-quoted heredoc — nothing inside is expanded at generation time.
    cat <<'____INSTALL_LOGIC'
set -euo pipefail

BOLD='\033[1m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; RED='\033[0;31m'
LAVENDER='\033[38;2;239;220;249m'; RESET='\033[0m'
_info()    { echo -e "  ${LAVENDER}${1}${RESET}"; }
_success() { echo -e "  ${GREEN}✓${RESET}  ${1}"; }
_warn()    { echo -e "  ${YELLOW}!${RESET}  ${1}"; }
_error()   { echo -e "  ${RED}✗${RESET}  ${1}" >&2; }

# base64 decode — handles macOS (BSD) and Linux (GNU)
_b64d() {
  case "$(uname -s)" in
    Darwin) base64 -D ;;
    *)      base64 -d ;;
  esac
}

# Only a leading $HOME is replaced; nothing in a destination is evaluated
_expand_dest() {
  case "$1" in
    '$HOME/'*) printf '%s\n' "$HOME/${1#'$HOME/'}" ;;
    *)         printf '%s\n' "$1" ;;
  esac
}

_show_info() {
  echo ""
  echo -e "${BOLD}Profile Container${RESET}"
  echo "  Name:    $_PROFILE_NAME"
  echo "  Desc:    $_PROFILE_DESC"
  echo "  Base:    $_PROFILE_BASE"
  echo "  Created: $_PROFILE_CREATED"
  echo "  Tools:   $_PROFILE_TOOLS"
  echo ""
  echo "  Files:"
  for _e in ${_FILES[@]+"${_FILES[@]}"}; do
    local _raw_dest="${_e%%|*}"
    echo "    $(_expand_dest "$_raw_dest")"
  done
  echo ""
}

_ensure_tool() {
  local tool="$1"
  case "$tool" in
    powerlevel10k)
      if ! { [ -f /opt/homebrew/share/powerlevel10k/powerlevel10k.zsh-theme ] || \
             [ -f /usr/share/powerlevel10k/powerlevel10k.zsh-theme ]; }; then
        _warn "powerlevel10k not installed"
        if command -v brew >/dev/null 2>&1; then
          _info "Installing powerlevel10k via Homebrew..."
          brew install powerlevel10k
        elif command -v apt-get >/dev/null 2>&1; then
          _error "powerlevel10k is not in apt repos — install manually or use the minimal profile"
          return 1
        else
          _error "Install powerlevel10k first: brew install powerlevel10k"
          return 1
        fi
      fi
      ;;
    oh-my-posh)
      if ! command -v oh-my-posh >/dev/null 2>&1; then
        _warn "oh-my-posh not installed"
        if command -v brew >/dev/null 2>&1; then
          _info "Installing oh-my-posh via Homebrew..."
          brew install jandedobbeleer/oh-my-posh/oh-my-posh
        elif command -v apt-get >/dev/null 2>&1 || command -v dnf >/dev/null 2>&1; then
          _info "Installing oh-my-posh via official script..."
          curl -s https://ohmyposh.dev/install.sh | bash -s -- -d ~/.local/bin
        else
          _error "Install oh-my-posh first: brew install jandedobbeleer/oh-my-posh/oh-my-posh"
          return 1
        fi
      fi
      ;;
  esac
}

_do_install() {
  local _ts
  _ts="$(date +%Y%m%d_%H%M%S)"

  echo ""
  echo -e "${BOLD}Installing: $_PROFILE_NAME${RESET}"
  echo ""

  # Ensure required tools are present
  for _tool in $_PROFILE_TOOLS; do
    _ensure_tool "$_tool" || exit 1
  done

  # Decode and place each file
  for _e in ${_FILES[@]+"${_FILES[@]}"}; do
    local _raw_dest="${_e%%|*}"
    local _b64="${_e#*|}"
    local _dest
    _dest="$(_expand_dest "$_raw_dest")"

    # Skip iTerm2 profiles if iTerm2 isn't installed
    if [[ "$_dest" == *"iTerm2"* ]] && \
       ! [ -d "$HOME/Library/Application Support/iTerm2" ]; then
      _warn "iTerm2 not found — skipping $(basename "$_dest")"
      continue
    fi

    # Skip Ghostty config if Ghostty isn't installed
    if [[ "$_dest" == *"ghostty"* ]] && \
       ! { [ -d "/Applications/Ghostty.app" ] || command -v ghostty >/dev/null 2>&1; }; then
      _warn "Ghostty not found — skipping $(basename "$_dest")"
      continue
    fi

    # Skip Kitty config if Kitty isn't installed
    if [[ "$_dest" == *"kitty"* ]] && \
       ! { [ -d "/Applications/kitty.app" ] || command -v kitty >/dev/null 2>&1; }; then
      _warn "Kitty not found — skipping $(basename "$_dest")"
      continue
    fi

    # Backup anything already at the destination
    if [ -e "$_dest" ] || [ -L "$_dest" ]; then
      # iTerm2 loads every file in DynamicProfiles, so its backups go elsewhere
      local _bakdir; _bakdir="$(dirname "$_dest")"
      if [ "$(basename "$_bakdir")" = "DynamicProfiles" ]; then
        _bakdir="$HOME/.dotfiles-backups/iterm2-dynamic-profiles"
        mkdir -p "$_bakdir"
      fi
      local _base; _base="$_bakdir/$(basename "$_dest").backup.${_ts}"
      local _bak="$_base" _n=0
      while [ -e "$_bak" ] || [ -L "$_bak" ]; do
        _n=$((_n + 1)); _bak="$_base.$_n"
      done
      mv "$_dest" "$_bak"
      _warn "backed up $(basename "$_dest") → $_bak"
    fi

    mkdir -p "$(dirname "$_dest")"
    printf '%s' "$_b64" | _b64d > "$_dest"
    _success "installed $(basename "$_dest")"
  done

  echo ""
  echo -e "${GREEN}Done.${RESET} '$_PROFILE_NAME' installed — all files are local copies."
  echo ""
  echo "  Next steps:"
  echo "    source ~/.zshrc   (or open a new terminal)"
  if printf '%s' "$_PROFILE_TOOLS" | grep -q powerlevel10k; then
    echo "    p10k configure    — interactive prompt tweaker (optional)"
  fi
  if [ -d "$HOME/Library/Application Support/iTerm2" ]; then
    echo "    In iTerm2 → Preferences → Profiles — set your new profile as default"
  fi
  echo ""
}

case "${1:-install}" in
  --info|-i|info) _show_info ;;
  install|*)      _do_install ;;
esac
____INSTALL_LOGIC

  } > "$output"

  chmod +x "$output"
}

# add_export_entry <file> — add it to cmd_export's list, unless an import
# would refuse it
add_export_entry() {
  local expr="$1"
  case "$1" in "$HOME"/*) expr="\$HOME/${1#"$HOME"/}" ;; esac
  if ! container_dest "$expr" >/dev/null; then
    warn "$1 — not included: profiles do not install files there or by that name"
    return 0
  fi
  entries+=( "$expr|$(b64_file "$1")" )
  success "captured $(basename "$1")"
}

# ── Command: export ───────────────────────────────────────────────────────────
cmd_export() {
  local name="Exported Profile"
  local desc="Live config snapshot"
  local output=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name|-n) name="$2";   shift 2 ;;
      --desc|-d) desc="$2";   shift 2 ;;
      -o|--output) output="$2"; shift 2 ;;
      *) error "Unknown option: $1"; usage; exit 1 ;;
    esac
  done

  [ -z "$output" ] && output="$(slugify "$name").profile.sh"

  header "Exporting live config → ${output}"

  local zshrc="$HOME/.zshrc"
  if [ ! -f "$zshrc" ]; then
    error "$HOME/.zshrc not found — nothing to export"
    exit 1
  fi

  local engine
  engine="$(detect_engine "$zshrc")"
  info "Detected prompt engine: $engine"

  local base tools
  case "$engine" in
    powerlevel10k) base="catppuccin"; tools="powerlevel10k" ;;
    oh-my-posh)    base="slabs";      tools="oh-my-posh"    ;;
    plain)         base="simple";     tools=""               ;;
    *)             base="unknown";     tools=""               ;;
  esac

  local -a entries=()

  # ~/.zshrc
  entries+=( "\$HOME/.zshrc|$(b64_file "$zshrc")" )
  success "captured ~/.zshrc"

  # Prompt theme file
  case "$engine" in
    powerlevel10k)
      if [ -f "$HOME/.p10k.zsh" ]; then
        entries+=( "\$HOME/.p10k.zsh|$(b64_file "$HOME/.p10k.zsh")" )
        success "captured ~/.p10k.zsh"
      fi
      ;;
    oh-my-posh)
      # Extract the theme path referenced in zshrc
      local omp_theme=""
      omp_theme="$(grep -E 'OMP_THEME=' "$zshrc" \
        | sed 's/.*OMP_THEME=//' \
        | tr -d '"'"'" \
        | head -1)" || true
      # a leading $HOME, ${HOME} or ~ is replaced as text; nothing is evaluated
      case "$omp_theme" in
        '$HOME/'*)   omp_theme="$HOME/${omp_theme#'$HOME/'}" ;;
        '${HOME}/'*) omp_theme="$HOME/${omp_theme#'${HOME}/'}" ;;
        '~/'*)       omp_theme="$HOME/${omp_theme#'~/'}" ;;
      esac
      if [ -n "$omp_theme" ] && [ -f "$omp_theme" ]; then
        add_export_entry "$omp_theme"
      elif [ -n "$omp_theme" ]; then
        warn "theme $omp_theme — not included: no file by that name (it is read as text, not run)"
      fi
      ;;
  esac

  # The tmux theme of the installed profile
  if [ -f "$HOME/.tmux.theme.conf" ]; then
    add_export_entry "$HOME/.tmux.theme.conf"
  fi

  # The Neovim theme
  if [ -f "$HOME/.config/dotfiles/theme.lua" ]; then
    add_export_entry "$HOME/.config/dotfiles/theme.lua"
  fi

  # iTerm2 DynamicProfiles
  local iterm_dp="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
  if [ -d "$iterm_dp" ]; then
    for f in "$iterm_dp"/*.json; do
      [ -f "$f" ] || continue
      add_export_entry "$f"
    done
  fi

  generate_container "$name" "$desc" "$base" "$tools" "$output" \
    "${entries[@]}"

  echo ""
  success "Saved → ${output}"
  info "To install it:  ./scripts/profile.sh import $(basename "$output")"
  echo ""
}

# ── Command: pack ─────────────────────────────────────────────────────────────
cmd_pack() {
  if [[ $# -eq 0 ]]; then
    error "Usage: profile.sh pack <colours> <style> [--name NAME] [-o FILE]"
    exit 1
  fi

  take_theme "$@"; shift "$PACK_SHIFT"
  local name=""
  local output=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name|-n)   name="$2";   shift 2 ;;
      -o|--output) output="$2"; shift 2 ;;
      *) error "Unknown option: $1"; exit 1 ;;
    esac
  done

  build_theme_files
  local theme="$PACK_COLOUR-$PACK_STYLE"
  [ -z "$name" ]   && name="$theme"
  [ -z "$output" ] && output="${theme}.profile.sh"

  header "Packing '${theme}' → ${output}"

  local -a entries=()
  local kind src rel label
  while IFS='|' read -r kind src rel label; do
    entries+=( "\$HOME/${rel}|$(b64_file "$src")" )
    success "packed $(basename "$src")"
  done <<< "$THEME_FILE_LIST"

  generate_container "$name" "$PACK_COLOUR colours, $PACK_STYLE style" "$theme" \
    "$(style_tools "$PACK_STYLE")" "$output" ${entries[@]+"${entries[@]}"}

  echo ""
  success "Saved → ${output}"
  info "To install it:  ./scripts/profile.sh import $(basename "$output")"
  echo ""
}

# ── Reading a container ───────────────────────────────────────────────────────
# A container may come from anyone. It is read as data (scripts/lib/container.sh)
# and installed by the code here: no command below runs it.
CONTAINER_DIR=""
CONTAINER_FILES=""
FETCH_DIR=""
cleanup_containers() { rm -rf "${CONTAINER_DIR:-}" "${FETCH_DIR:-}"; }

# open_container <file> — set CONTAINER_FILES, or say why it is refused
open_container() {
  [ -n "$CONTAINER_DIR" ] || CONTAINER_DIR="$(mktemp -d)"
  trap cleanup_containers EXIT
  local into
  into="$(mktemp -d "$CONTAINER_DIR/XXXXXX")"
  CONTAINER_FILES="$(container_load "$1" "$into")" || {
    error "Refused. Nothing was changed."
    exit 1
  }
}

show_container() {
  local key decoded dest
  echo ""
  echo -e "${BOLD}Profile Container${RESET}"
  for key in Name Desc Base Created Tools; do
    printf '  %-8s %s\n' "$key:" "$(container_header "$1" "$key")"
  done
  echo ""
  echo "  Files:"
  while IFS=$'\t' read -r decoded dest; do
    printf '    %s\n' "$dest"
  done <<< "$CONTAINER_FILES"
  echo ""
}

# ensure_container_tool <name> — only the two prompt engines are known
ensure_container_tool() {
  local formula
  case "$1" in
    oh-my-posh)
      command -v oh-my-posh >/dev/null 2>&1 && return 0
      formula="jandedobbeleer/oh-my-posh/oh-my-posh" ;;
    powerlevel10k)
      { [ -f /opt/homebrew/share/powerlevel10k/powerlevel10k.zsh-theme ] ||
        [ -f /usr/share/powerlevel10k/powerlevel10k.zsh-theme ]; } && return 0
      formula="powerlevel10k" ;;
    *) warn "unknown tool in this container, not installed: $1"; return 0 ;;
  esac
  if command -v brew >/dev/null 2>&1; then
    info "Installing $1 via Homebrew..."
    brew install "$formula"
  else
    error "This profile needs $1. Install it, then try again."
    return 1
  fi
}

# can_write_to <destination> — checked for every file before any is replaced
can_write_to() {
  local folder
  if [ -d "$1" ]; then
    error "$1 is a folder, so no file can be installed there"
    return 1
  fi
  folder="$(dirname "$1")"
  while [ ! -e "$folder" ] && [ ! -L "$folder" ]; do folder="$(dirname "$folder")"; done
  if [ ! -d "$folder" ] || [ ! -w "$folder" ]; then
    error "cannot install $1: $folder is not a folder you can write to"
    return 1
  fi
}

# install_container <file> — after open_container
install_container() {
  local tool tools decoded dest kind ts bak
  ts="$(date +%Y%m%d_%H%M%S)"
  while IFS=$'\t' read -r decoded dest; do
    can_write_to "$dest" || { error "Nothing was changed."; exit 1; }
  done <<< "$CONTAINER_FILES"
  read -r -a tools <<< "$(container_header "$1" Tools)"
  for tool in ${tools[@]+"${tools[@]}"}; do
    ensure_container_tool "$tool" || { error "Nothing was changed."; exit 1; }
  done
  while IFS=$'\t' read -r decoded dest; do
    case "$dest" in
      */iTerm2/DynamicProfiles/*) kind=iterm ;;
      */.config/ghostty/config)   kind=ghostty ;;
      */.config/kitty/kitty.conf) kind=kitty ;;
      *) kind="file" ;;
    esac
    if ! profile_wants "$kind"; then
      warn "$kind not found — skipping $(basename "$dest")"
      continue
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
      bak="$(backup_path "$dest" "$ts")"
      mv "$dest" "$bak"
      warn "backed up $(basename "$dest") → $bak"
    fi
    mkdir -p "$(dirname "$dest")"
    cp "$decoded" "$dest"
    chmod 644 "$dest"
    success "installed $(basename "$dest")"
  done <<< "$CONTAINER_FILES"
  echo ""
  success "Done — all files are local copies. Open a new terminal to use them."
  echo ""
}

# ── Command: import ───────────────────────────────────────────────────────────
cmd_import() {
  local container="${1:-}"
  if [ -z "$container" ] || [ ! -f "$container" ]; then
    error "Usage: profile.sh import <container.sh>"
    exit 1
  fi
  open_container "$container"
  show_container "$container"
  install_container "$container"
}

# ── Command: info ─────────────────────────────────────────────────────────────
cmd_info() {
  local container="${1:-}"
  if [ -z "$container" ] || [ ! -f "$container" ]; then
    error "Usage: profile.sh info <container.sh>"
    exit 1
  fi
  open_container "$container"
  show_container "$container"
}

# ── Command: list ─────────────────────────────────────────────────────────────
cmd_list() {
  local name
  header "Colour sets"
  echo ""
  for name in $(theme_colour_list "$REPO_ROOT"); do
    printf "  ${BOLD}%-20s${RESET} ${DIM}%s${RESET}\n" "$name" "$(theme_get "$REPO_ROOT/themes/colours/$name.conf" description)"
  done
  header "Styles"
  echo ""
  for name in $(theme_style_list "$REPO_ROOT"); do
    printf "  ${BOLD}%-20s${RESET} ${DIM}%s${RESET}\n" "$name" "$(theme_style_get "$REPO_ROOT" "$name" description)"
  done
  echo ""
  echo "  Pack one with:  ./scripts/profile.sh pack <colours> <style>"
  echo ""
}

# Copy a container's files into a flat directory, named as they would install
extract_to_dir() {
  local decoded dest
  open_container "$1"
  while IFS=$'\t' read -r decoded dest; do
    cp "$decoded" "$2/$(basename "$dest")"
  done <<< "$CONTAINER_FILES"
}

# Copy the live files a container would replace into a flat directory
extract_live_to_dir() {
  local decoded dest
  open_container "$1"
  while IFS=$'\t' read -r decoded dest; do
    if [ -f "$dest" ]; then cp "$dest" "$2/$(basename "$dest")"; fi
  done <<< "$CONTAINER_FILES"
}

# ── Command: diff ─────────────────────────────────────────────────────────────
cmd_diff() {
  if [[ $# -eq 0 ]]; then
    error "Usage: profile.sh diff <container.sh> [<other-container.sh>]"
    exit 1
  fi

  local left="$1" right="${2:-}"
  [ -f "$left" ] || { error "Not found: $left"; exit 1; }
  [ -n "$right" ] && { [ -f "$right" ] || { error "Not found: $right"; exit 1; }; }

  local tmpA tmpB
  CONTAINER_DIR="$(mktemp -d)"
  trap cleanup_containers EXIT
  tmpA="$(mktemp -d "$CONTAINER_DIR/XXXXXX")"; tmpB="$(mktemp -d "$CONTAINER_DIR/XXXXXX")"

  extract_to_dir "$left" "$tmpA"

  if [ -n "$right" ]; then
    extract_to_dir "$right" "$tmpB"
    header "Diff: $(basename "$left")  vs  $(basename "$right")"
  else
    extract_live_to_dir "$left" "$tmpB"
    header "Diff: $(basename "$left")  vs  live files"
  fi

  echo ""
  local found_diff=false
  shopt -s dotglob   # .zshrc and .p10k.zsh are hidden files

  for f in "$tmpA"/*; do
    [ -f "$f" ] || continue
    local fname; fname="$(basename "$f")"
    local other="$tmpB/$fname"
    if [ ! -f "$other" ]; then
      warn "$fname — not present on the right side"
      found_diff=true
    elif diff -q "$f" "$other" >/dev/null 2>&1; then
      success "$fname — identical"
    else
      found_diff=true
      echo -e "\n${BOLD}--- $fname${RESET}"
      # no colour: what a file holds must not reach the terminal as codes
      diff -u "$other" "$f" | container_clean || true
    fi
  done

  for f in "$tmpB"/*; do
    [ -f "$f" ] || continue
    local fname; fname="$(basename "$f")"
    [ -f "$tmpA/$fname" ] || { warn "$fname — only on right side"; found_diff=true; }
  done

  echo ""
  $found_diff || success "No differences found"
}

# _restore_target <backup> <timestamp> — the file a backup was taken from
_restore_target() {
  local orig="${1%.backup."$2"}"
  case "$orig" in
    "$HOME/.dotfiles-backups/iterm2-dynamic-profiles/"*)
      orig="$HOME/Library/Application Support/iTerm2/DynamicProfiles/$(basename "$orig")" ;;
  esac
  printf '%s\n' "$orig"
}

# ── Command: rollback ─────────────────────────────────────────────────────────
cmd_rollback() {
  local list_only=false
  for arg in "$@"; do
    case "$arg" in
      --list|-l) list_only=true ;;
      *) error "Unknown option: $arg"; exit 1 ;;
    esac
  done

  header "Rollback — restore a previous backup set"

  local -a scan_dirs=("$HOME" "$HOME/oh-my-posh" "$HOME/.config/ghostty" "$HOME/.config/kitty")
  local iterm_dp="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
  [ -d "$iterm_dp" ] && scan_dirs+=("$iterm_dp")
  local iterm_bk="$HOME/.dotfiles-backups/iterm2-dynamic-profiles"
  [ -d "$iterm_bk" ] && scan_dirs+=("$iterm_bk")

  local -a bak_files=()
  while IFS= read -r f; do
    bak_files+=("$f")
  done < <(
    for d in "${scan_dirs[@]}"; do
      [ -d "$d" ] && find "$d" -maxdepth 1 -name "*.backup.*" 2>/dev/null
    done | sort
  )

  if [ ${#bak_files[@]} -eq 0 ]; then
    warn "No backup files found"
    return
  fi

  # Collect unique timestamps (everything after the last .backup.)
  local -a timestamps=()
  for f in "${bak_files[@]}"; do
    local ts="${f##*.backup.}"
    local seen=false
    for t in ${timestamps[@]+"${timestamps[@]}"}; do
      [ "$t" = "$ts" ] && seen=true && break
    done
    $seen || timestamps+=("$ts")
  done
  IFS=$'\n' read -r -a timestamps <<< "$(printf '%s\n' "${timestamps[@]}" | sort -r)"; unset IFS

  if $list_only; then
    echo ""
    echo "  Available backup sets:"
    echo ""
    for ts in "${timestamps[@]}"; do
      local count=0
      for f in "${bak_files[@]}"; do [[ "$f" == *".backup.$ts" ]] && (( count++ )) || true; done
      printf "    %s  (%d file(s))\n" "$ts" "$count"
    done
    echo ""
    return
  fi

  echo ""
  echo "  Backup sets (most recent first):"
  echo ""
  local i=1
  for ts in "${timestamps[@]}"; do
    local count=0
    for f in "${bak_files[@]}"; do [[ "$f" == *".backup.$ts" ]] && (( count++ )) || true; done
    printf "  ${BOLD}%d)${RESET}  %s  (%d file(s))\n" "$i" "$ts" "$count"
    (( i++ ))
  done
  echo ""
  echo -e "  ${BOLD}q)${RESET} Cancel"
  echo ""

  local choice
  read -r -p "  Choose a set to restore [1]: " choice
  choice="${choice:-1}"
  case "$choice" in
    q|Q) info "Aborted."; return ;;
    *)
      if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > ${#timestamps[@]} )); then
        error "Invalid choice"; exit 1
      fi
      ;;
  esac

  local selected_ts="${timestamps[$((choice - 1))]}"
  local -a to_restore=()
  for f in "${bak_files[@]}"; do
    [[ "$f" == *".backup.$selected_ts" ]] && to_restore+=("$f")
  done

  echo ""
  info "Files to restore:"
  echo ""
  for bak in "${to_restore[@]}"; do
    local orig; orig="$(_restore_target "$bak" "$selected_ts")"
    printf "    %s\n    → %s\n\n" "$bak" "$orig"
  done

  read -r -p "  Proceed? [y/N] " confirm
  case "$confirm" in
    y|Y)
      for bak in "${to_restore[@]}"; do
        local orig; orig="$(_restore_target "$bak" "$selected_ts")"
        mkdir -p "$(dirname "$orig")"
        cp "$bak" "$orig"
        success "restored $(basename "$orig")"
      done
      echo ""
      success "Rollback complete — source ~/.zshrc or open a new terminal"
      ;;
    *) info "Aborted." ;;
  esac
}
 
# ── Command: push ─────────────────────────────────────────────────────────────
cmd_push() {
  local container="${1:-}"
  local public_flag=""   # a secret gist unless --public is given: a container can hold shell config
  shift || true
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --private) public_flag=""; shift ;;
      --public)  public_flag="--public"; shift ;;
      *) error "Unknown option: $1"; exit 1 ;;
    esac
  done

  if [ -z "$container" ] || [ ! -f "$container" ]; then
    error "Usage: profile.sh push <container.sh> [--public]   (a secret gist by default)"
    exit 1
  fi

  if ! command -v gh >/dev/null 2>&1; then
    error "gh CLI not found"
    info "Install: brew install gh"
    info "Auth:    gh auth login"
    exit 1
  fi

  header "Pushing $(basename "$container") to GitHub Gist"

  local url
  # shellcheck disable=SC2086
  url="$(gh gist create $public_flag --filename "$(basename "$container")" "$container")"

  echo ""
  success "Published → $url"
  info "Others can install with:"
  echo ""
  echo "    ./scripts/profile.sh fetch $url"
  echo ""
}

# ── Command: fetch ────────────────────────────────────────────────────────────
cmd_fetch() {
  local url="${1:-}"
  if [ -z "$url" ]; then
    error "Usage: profile.sh fetch <gist-url>"
    exit 1
  fi

  header "Fetching profile"

  # a private folder with a random name (BSD mktemp keeps X's before a suffix)
  local tmpfile
  FETCH_DIR="$(mktemp -d)"
  trap cleanup_containers EXIT
  tmpfile="$FETCH_DIR/container.profile.sh"

  if [[ "$url" =~ gist\.github\.com ]]; then
    command -v gh >/dev/null 2>&1 || { error "gh CLI required for Gist URLs — install with: brew install gh"; exit 1; }
    local gist_id="${url##*/}"
    gh gist view "$gist_id" --raw > "$tmpfile"
  else
    command -v curl >/dev/null 2>&1 || { error "curl not found"; exit 1; }
    curl -fsSL "$url" -o "$tmpfile"
  fi
  success "Downloaded"

  open_container "$tmpfile"
  show_container "$tmpfile"
  warn "These files can run commands: a .zshrc runs when you open a shell, and terminal"
  warn "and prompt configs can start programs too. Install only from someone you trust."
  echo ""
  read -r -p "  Install this profile? [y/N] " choice || choice=""
  case "$choice" in
    y|Y) install_container "$tmpfile" ;;
    *)   info "Aborted." ;;
  esac
}

# ── Command: patch ────────────────────────────────────────────────────────────
cmd_patch() {
  if [[ $# -eq 0 ]]; then
    error "Usage: profile.sh patch <colours> <style> [--files KEYS] [-o FILE]"
    echo ""
    echo "  File keys (comma-separated): zshrc, theme, ghostty, kitty, iterm, tmux, nvim"
    echo "  Example:  ./scripts/profile.sh patch velvet slabs --files ghostty,kitty -o terminal.profile.sh"
    echo ""
    exit 1
  fi

  take_theme "$@"; shift "$PACK_SHIFT"
  local profile_name="$PACK_COLOUR-$PACK_STYLE"
  local files_arg="" output="" name=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --files|-f) files_arg="$2"; shift 2 ;;
      -o|--output) output="$2";  shift 2 ;;
      --name|-n)   name="$2";    shift 2 ;;
      *) error "Unknown option: $1"; exit 1 ;;
    esac
  done

  build_theme_files
  local valid_keys="zshrc, theme, ghostty, kitty, iterm, tmux, nvim"
  local kind src rel label

  # Interactive picker if --files not given
  if [ -z "$files_arg" ]; then
    echo ""
    echo "  Available files in '${profile_name}':"
    echo ""
    while IFS='|' read -r kind src rel label; do
      echo "    $kind"
    done <<< "$THEME_FILE_LIST"
    echo ""
    read -r -p "  Files to include (comma-separated): " files_arg
    [ -z "$files_arg" ] && { info "Aborted."; exit 0; }
  fi

  [ -z "$name" ]   && name="${profile_name}-patch"
  [ -z "$output" ] && output="${profile_name}-patch.profile.sh"

  header "Creating patch '${profile_name}' [${files_arg}] → ${output}"

  local -a entries=()
  IFS=',' read -ra keys_arr <<< "$files_arg"
  for raw_key in "${keys_arr[@]}"; do
    local key="${raw_key// /}"
    case "$key" in
      zshrc|theme|ghostty|kitty|iterm|tmux|nvim) ;;
      *) warn "Unknown key: $key  (valid: $valid_keys)"; continue ;;
    esac
    local found=""
    while IFS='|' read -r kind src rel label; do
      [ "$kind" = "$key" ] || continue
      entries+=( "\$HOME/${rel}|$(b64_file "$src")" )
      success "packed $key"
      found=yes
    done <<< "$THEME_FILE_LIST"
    [ -n "$found" ] || warn "$key — not found in $profile_name, skipping"
  done

  if [ ${#entries[@]} -eq 0 ]; then
    error "No files to pack — aborting"
    exit 1
  fi

  generate_container "$name" "Patch for $profile_name — files: ${files_arg}" \
    "$profile_name" "$(style_tools "$PACK_STYLE")" "$output" \
    ${entries[@]+"${entries[@]}"}

  echo ""
  success "Saved → ${output}"
  info "Installs only: ${files_arg}"
  echo ""
}

# ── Main dispatch ─────────────────────────────────────────────────────────────
case "${1:-}" in
  export)   shift; cmd_export   "$@" ;;
  pack)     shift; cmd_pack     "$@" ;;
  patch)    shift; cmd_patch    "$@" ;;
  import)   shift; cmd_import   "$@" ;;
  info)     shift; cmd_info     "$@" ;;
  diff)     shift; cmd_diff     "$@" ;;
  rollback) shift; cmd_rollback "$@" ;;
  push)     shift; cmd_push     "$@" ;;
  fetch)    shift; cmd_fetch    "$@" ;;
  list)           cmd_list ;;
  -h|--help|help|"") usage ;;
  *) error "Unknown command: $1"; usage; exit 1 ;;
esac
