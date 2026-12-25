#!/usr/bin/env bash
# ============================================================================
# brewfile-maker.sh — Interactive curated Brewfile builder
#
# Lists the root Brewfile (plus the entries of the preset you start from), lets
# you pick exactly what you want via fzf multi-select, and writes a named Brewfile preset to Brewfile.d/<name>.
#
# Usage:
#   ./scripts/brewfile-maker.sh                    interactive — pick name + packages
#   ./scripts/brewfile-maker.sh <name>             edit <name>, or start it with nothing selected
#   ./scripts/brewfile-maker.sh <name> --from <preset>  start pre-checked from a preset
#   ./scripts/brewfile-maker.sh --list             list saved presets
#   ./scripts/brewfile-maker.sh --install <name>   run brew bundle for a preset
#   ./scripts/brewfile-maker.sh --show <name>      print a preset's contents
#   ./scripts/brewfile-maker.sh --diff <a> <b>     diff two presets
#
# Presets are stored as Brewfile.d/<name>. Git tracks core, dev and security; yours stay local.
# Saving rewrites the preset, so hand-written comments in it are not kept.
# The root Brewfile (the curated list for a new Mac) is never modified.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
MASTER="$REPO_ROOT/Brewfile"
PRESET_DIR="$REPO_ROOT/Brewfile.d"

# ── Colors ────────────────────────────────────────────────────────────────────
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

# ── Require fzf ───────────────────────────────────────────────────────────────
if ! command -v fzf >/dev/null 2>&1; then
  echo "fzf is required for interactive mode. Install: brew install fzf" >&2
  exit 1
fi

mkdir -p "$PRESET_DIR"

# ── Parse master Brewfile into categorised display lines ─────────────────────
#
# Each line fed to fzf has the form:
#   [TYPE] entry  |  description
#
# We auto-categorise based on known keywords so the list is scannable.

categorise() {
  local type="$1" entry="$2"

  case "$type" in
    tap)
      echo "tap"
      return
      ;;
    brew)
      case "$entry" in
        bat|eza|fd|fzf|btop|lazygit|zoxide|atuin|direnv|git-delta|xplr|nushell|fastfetch|yazi|ripgrep|tlrc|bash|zsh-autosuggestions|zsh-history-substring-search|zsh-syntax-highlighting)
          echo "terminal" ;;
        git|git-gui|gh|hub|git-lfs)
          echo "git" ;;
        neovim|lua-language-server|tree-sitter)
          echo "editor" ;;
        tmux|nowplaying-cli|pam-reattach)
          echo "tmux" ;;
        oh-my-posh|starship|powerlevel10k)
          echo "prompt" ;;
        ollama|opencode)
          echo "ai" ;;
        gnupg|pam-reattach|socat|telnet|dockutil)
          echo "system" ;;
        nmap|masscan|gobuster|hydra|john-jumbo|katana|sherlock|shodan|theharvester|falco|ghidra)
          echo "security" ;;
        docker-compose|exiftool)
          echo "devops" ;;
        *)
          echo "other" ;;
      esac
      ;;
    cask)
      case "$entry" in
        iterm2|kitty|ghostty|warp|wezterm|alacritty|font-*)
          echo "terminal-app" ;;
        visual-studio-code|neovide|zed|cursor)
          echo "editor-app" ;;
        docker-desktop|postman|github|android-studio|temurin|azure-cli)
          echo "dev-app" ;;
        brave-browser|firefox|google-chrome|arc)
          echo "browser" ;;
        notion|obsidian|rectangle|keka|karabiner-elements|suspicious-package|teamviewer)
          echo "utility" ;;
        caido|ghidra|wireshark-app|maltego)
          echo "security-app" ;;
        claude|claude-code|ollama-app)
          echo "ai-app" ;;
        *)
          echo "other-app" ;;
      esac
      ;;
    vscode)
      case "$entry" in
        ms-python.*|ms-toolsai.*) echo "vscode-python" ;;
        ms-vscode.cpp*|ms-vscode.cmake*) echo "vscode-cpp" ;;
        vscjava.*|oracle.*|redhat.java) echo "vscode-java" ;;
        github.*) echo "vscode-github" ;;
        anthropic.*) echo "vscode-ai" ;;
        dracula*|pkief.*|josemurilloc.*|github.github*) echo "vscode-theme" ;;
        *shellcheck*|*shell-format*|foxundermoon.*) echo "vscode-shell" ;;
        *) echo "vscode-other" ;;
      esac
      ;;
    *)
      echo "other"
      ;;
  esac
}

# A Brewfile entry, the whole line: type, a quoted name (letters, digits and @ . _ + / -),
# then only options that are
# known and written out (link:, restart_service:, greedy:, args: ["…"], a tap's URL),
# and at most a comment. A Brewfile is Ruby: anything else on a line (#{...}, a call, a
# second statement) could run when the preset is installed, so such a line is skipped
# instead of being copied into a preset the picker shows as just a name.
_Q='"[^"#\\]*"'
_OPT="(link|restart_service|greedy):[[:space:]]*(true|false|:changed|:immediate)"
_ARGS="args:[[:space:]]*\\[(${_Q}(,[[:space:]]*${_Q})*)?\\]"
ENTRY_RE="^(tap|brew|cask|vscode)[[:space:]]+\"([A-Za-z0-9@._+/-]+)\"([[:space:]]*,[[:space:]]*(${_OPT}|${_ARGS}|${_Q}))*[[:space:]]*(#.*)?\$"
# a line that starts like an entry but does not fit the grammar
LOOKS_LIKE_ENTRY='^(tap|brew|cask|vscode)[[:space:]]'

# plain_entry <line> — true for a line that fits the grammar and holds no control
# character. A TAB inside a name would split a picker row (rows are TAB-separated) and
# let the tail of the name pass as the start of a line of its own.
plain_entry() {
  [[ "$1" == *[[:cntrl:]]* ]] && return 1
  [[ "$1" =~ $ENTRY_RE ]]
}

# rows <file> <marker> <keys to skip> — one picker row per entry in <file>:
#   display text <TAB> the Brewfile line exactly as written
# The line travels with the row, so nothing is rebuilt from the display text.
rows() {
  local file="$1" marker="$2" seen="$3" line type name key opts
  while IFS= read -r line || [ -n "$line" ]; do
    if ! plain_entry "$line"; then
      [[ "$line" =~ $LOOKS_LIKE_ENTRY ]] && printf 'skipped, not a plain entry: %s\n' "${line//[[:cntrl:]]/?}" >&2
      continue
    fi
    type="${BASH_REMATCH[1]}"
    name="${BASH_REMATCH[2]}"
    key="$type $name"
    [[ "$seen" == *$'\n'"$key"$'\n'* ]] && continue
    seen="$seen$key"$'\n'
    # the options are shown, so what is chosen is what is read
    opts="${line#*\"$name\"}"; opts="${opts%%#*}"
    opts="$(printf '%s' "$opts" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    printf '%s [%-14s] %s %s%s\t%s\n' \
      "$marker" "$(categorise "$type" "$name")" "$type" "$name" "${opts:+  $opts}" "$line"
  done < "$file"
}

# entry_keys <file> — "type name" for every entry, between newlines
entry_keys() {
  local line keys=$'\n'
  while IFS= read -r line || [ -n "$line" ]; do
    plain_entry "$line" || continue
    keys="$keys${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"$'\n'
  done < "$1"
  printf '%s\n.' "$keys"
}

# ── Interactive picker ────────────────────────────────────────────────────────
# Prints the chosen Brewfile lines. The entries of the preset being edited come
# first and start selected, including ones the root Brewfile does not list.
run_picker() {
  local precheck_file="${1:-}"
  local preset_rows="" skip=$'\n' actions="" count=0 i=1

  if [ -n "$precheck_file" ]; then
    preset_rows="$(rows "$precheck_file" '*>' $'\n')"
    skip="$(entry_keys "$precheck_file")"
    skip="${skip%.}"
    if [ -n "$preset_rows" ]; then
      count="$(printf '%s\n' "$preset_rows" | wc -l | tr -d ' ')"
    fi
  fi

  # *> is only text: select those rows once the list has loaded
  while [ "$i" -le "$count" ]; do
    actions="${actions}pos($i)+select+"
    i=$((i + 1))
  done

  {
    if [ -n "$preset_rows" ]; then printf '%s\n' "$preset_rows"; fi
    rows "$MASTER" '  ' "$skip" | LC_ALL=C sort
  } | fzf \
    --multi \
    --sync \
    --delimiter=$'\t' \
    --with-nth=1 \
    --prompt="  Pick packages (Tab=toggle, Enter=confirm): " \
    --header="$(printf '%s\n%s' \
      "  Tab: toggle │ Enter: save │ Ctrl-A: all │ Ctrl-D: none │ Esc: cancel" \
      "  *> = in the starting preset (listed first, already selected)")" \
    --height=90% \
    --layout=reverse \
    --border=rounded \
    --color="bg+:#341948,bg:#0E050F,spinner:#69307A,hl:#EFDCF9" \
    --color="fg:#EFDCF9,header:#4c1f5e,info:#69307A,pointer:#EFDCF9" \
    --color="marker:#69307A,fg+:#EFDCF9,prompt:#69307A,hl+:#EFDCF9" \
    --bind "ctrl-a:select-all,ctrl-d:deselect-all" \
    --bind "load:${actions}first" \
    | cut -f2-
}

# ── Write a Brewfile from selected lines ─────────────────────────────────────
write_preset() {
  local name="$1" selected="$2"
  local out="$PRESET_DIR/$name"

  # the picker's answer is checked again: only whole, plain lines are written
  local kept="" line
  while IFS= read -r line || [ -n "$line" ]; do
    plain_entry "$line" && kept="$kept$line"$'\n'
  done <<< "$selected"
  selected="$kept"

  {
    printf '# Brewfile preset: %s\n' "$name"
    printf '# Generated by brewfile-maker.sh — %s\n' "$(date +%Y-%m-%d)"
    printf '# Install: brew bundle install --file=Brewfile.d/%s\n' "$name"

    # One block per type; the order within a type is kept
    local type lines
    for type in tap brew cask vscode; do
      lines="$(grep -E "^${type}[[:space:]]" <<< "$selected" || true)"
      if [ -n "$lines" ]; then
        printf '\n# %s\n%s\n' "$type" "$lines"
      fi
    done
  } > "$out"

  echo "$out"
}

# ── Sub-commands ──────────────────────────────────────────────────────────────

cmd_list() {
  header "Saved presets (Brewfile.d/)"
  echo ""
  if [ -z "$(ls -A "$PRESET_DIR" 2>/dev/null)" ]; then
    info "No presets yet. Run ./scripts/brewfile-maker.sh to create one."
    return
  fi
  for f in "$PRESET_DIR"/*; do
    local name; name="$(basename "$f")"
    local count; count="$(grep -c '^brew\|^cask\|^vscode' "$f" 2>/dev/null || echo 0)"
    local desc; desc="$(grep '^# Generated' "$f" 2>/dev/null | sed 's/# Generated by.*//' || true)"
    printf "  ${BOLD}${LAVENDER}%-20s${RESET}  ${DIM}%3d packages${RESET}\n" "$name" "$count"
  done
  echo ""
}

cmd_show() {
  local name="${1:?show requires a preset name}"
  local f="$PRESET_DIR/$name"
  [ -f "$f" ] || { error "Preset not found: $f"; exit 1; }
  if command -v bat >/dev/null 2>&1; then
    bat --language=ruby --style=numbers "$f"
  else
    cat "$f"
  fi
}

cmd_install() {
  local name="${1:?install requires a preset name}"
  local f="$PRESET_DIR/$name"
  [ -f "$f" ] || { error "Preset not found: $f"; exit 1; }
  header "Installing preset: $name"
  brew bundle install --file="$f"
  success "Done"
}

cmd_diff() {
  local a="${1:?diff requires two preset names}" b="${2:?diff requires two preset names}"
  local fa="$PRESET_DIR/$a" fb="$PRESET_DIR/$b"
  [ -f "$fa" ] || { error "Preset not found: $fa"; exit 1; }
  [ -f "$fb" ] || { error "Preset not found: $fb"; exit 1; }
  diff --color=always -u "$fa" "$fb" | less -R
}

cmd_make() {
  local name="${1:-}"
  local from_preset="${2:-}"

  # Prompt for name if not given
  if [ -z "$name" ]; then
    echo ""
    read -r -p "  Preset name (e.g. core, dev, work): " name
    name="${name// /-}"  # spaces → hyphens
  fi

  if [ -z "$name" ]; then
    error "Preset name is required"
    exit 1
  fi

  local precheck_file=""
  if [ -n "$from_preset" ]; then
    precheck_file="$PRESET_DIR/$from_preset"
    [ -f "$precheck_file" ] || { error "Source preset not found: $precheck_file"; exit 1; }
    info "Starting from preset: $from_preset (pre-checked entries marked *>)"
  elif [ -f "$PRESET_DIR/$name" ]; then
    precheck_file="$PRESET_DIR/$name"
    info "Editing existing preset: $name (current entries marked *>)"
  fi

  echo ""
  info "Opening package picker..."
  echo ""

  # Run picker
  local selected status=0
  selected="$(run_picker "$precheck_file")" || status=$?
  case "$status" in
    0) ;;
    1|130)   # no match, or Esc / Ctrl-C
      warn "Nothing selected or picker cancelled."
      exit 0 ;;
    *)
      error "The picker failed (exit $status); preset not written."
      exit 1 ;;
  esac

  if [ -z "$selected" ]; then
    warn "No packages selected — preset not written."
    exit 0
  fi

  local count; count="$(echo "$selected" | grep -c 'brew\|cask\|vscode' || true)"
  local out
  out="$(write_preset "$name" "$selected")"

  echo ""
  success "Preset saved: $out  (${count} packages)"
  echo ""
  info "To install:"
  info "  brew bundle install --file=Brewfile.d/$name"
  info ""
  info "To share: send Brewfile.d/$name — it's a plain Brewfile."
}

# ── Dispatch ──────────────────────────────────────────────────────────────────
case "${1:-}" in
  --list|-l)       cmd_list ;;
  --show)          cmd_show "${2:-}" ;;
  --install)       cmd_install "${2:-}" ;;
  --diff)          cmd_diff "${2:-}" "${3:-}" ;;
  --help|-h)
    echo ""
    echo -e "${BOLD}${PURPLE}brewfile-maker.sh${RESET} — curated Brewfile builder"
    echo ""
    echo "  ./scripts/brewfile-maker.sh                    interactive builder"
    echo "  ./scripts/brewfile-maker.sh <name>             create/edit named preset"
    echo "  ./scripts/brewfile-maker.sh <name> --from <p>  start pre-checked from preset"
    echo "  ./scripts/brewfile-maker.sh --list             list saved presets"
    echo "  ./scripts/brewfile-maker.sh --show <name>      print preset contents"
    echo "  ./scripts/brewfile-maker.sh --install <name>   brew bundle install a preset"
    echo "  ./scripts/brewfile-maker.sh --diff <a> <b>     diff two presets"
    echo ""
    echo "  Presets are saved to Brewfile.d/<name>; only core, dev and security are tracked in git."
    echo "  The master Brewfile is never modified."
    echo ""
    ;;
  *)
    # Positional: name [--from preset]
    NAME="${1:-}"
    FROM=""
    shift || true
    while [ $# -gt 0 ]; do
      case "$1" in
        --from) FROM="${2:?--from requires a preset name}"; shift 2 ;;
        *) error "Unknown option: $1"; exit 1 ;;
      esac
    done
    cmd_make "$NAME" "$FROM"
    ;;
esac
