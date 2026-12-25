#!/usr/bin/env bash
# ============================================================================
# brew-audit.sh — Detect drift between installed Homebrew packages and Brewfile
#
# Usage:
#   ./scripts/brew-audit.sh               show packages missing from Brewfile + not installed
#   ./scripts/brew-audit.sh --fix         add all untracked installed packages to Brewfile
#   ./scripts/brew-audit.sh --install     install all Brewfile packages not yet installed
#   ./scripts/brew-audit.sh --ignore steam cask:kodi   stop asking about these (personal list)
#
# A package listed in any preset in Brewfile.d/ counts as listed. The ignore list is
# ~/.config/dotfiles/brew-ignore, outside the repository. Logic: scripts/lib/brew-drift.sh.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
BREWFILE="$REPO_ROOT/Brewfile"
# shellcheck source=lib/brew-drift.sh
. "$SCRIPT_DIR/lib/brew-drift.sh"

BOLD='\033[1m'
PURPLE='\033[38;2;105;48;122m'
LAVENDER='\033[38;2;239;220;249m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
RESET='\033[0m'

info()    { echo -e "  ${LAVENDER}${1}${RESET}"; }
success() { echo -e "  ${GREEN}✓${RESET}  ${1}"; }
warn()    { echo -e "  ${YELLOW}!${RESET}  ${1}"; }
fail()    { echo -e "  ${RED}✗${RESET}  ${1}"; }
header()  { echo -e "\n${BOLD}${PURPLE}${1}${RESET}\n"; }

if ! command -v brew >/dev/null 2>&1; then
  echo "brew not found — this script is macOS/Homebrew only" >&2
  exit 1
fi

FIX=false
INSTALL=false
MAKE_PRESET=false
IGNORE=()
while [ $# -gt 0 ]; do
  case "$1" in
    --fix)          FIX=true; shift ;;
    --install)      INSTALL=true; shift ;;
    --make-preset)  MAKE_PRESET=true; shift ;;
    --ignore)
      shift
      [ $# -gt 0 ] || { echo "--ignore needs at least one package name" >&2; exit 1; }
      while [ $# -gt 0 ]; do case "$1" in --*) break ;; *) IGNORE+=("$1"); shift ;; esac; done ;;
    -h|--help)
      echo "Usage: ./scripts/brew-audit.sh [--fix] [--install] [--make-preset] [--ignore NAME...]"
      echo "  (no flags)     show drift report"
      echo "  --fix          append untracked formulae and casks to Brewfile"
      echo "  --install      install Brewfile packages not yet present"
      echo "  --make-preset  launch brewfile-maker.sh to build a curated preset"
      echo "  --ignore       stop asking about packages (cask:NAME or brew:NAME for one kind);"
      echo "                 saved in ~/.config/dotfiles/brew-ignore, outside the repository"
      exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [ "${#IGNORE[@]}" -gt 0 ]; then
  brew_drift_ignore "${IGNORE[@]}" || exit 1
  success "Ignored: ${IGNORE[*]}  (list: $BREW_IGNORE_FILE)"
fi

header "Brew Audit"

# ── Gather data ───────────────────────────────────────────────────────────────
brew_drift "$REPO_ROOT"
not_installed="$DRIFT_MISSING_FORMULAE"
untracked="$DRIFT_UNTRACKED_FORMULAE"
casks_missing="$DRIFT_MISSING_CASKS"
casks_untracked="$DRIFT_UNTRACKED_CASKS"

# ── Report ────────────────────────────────────────────────────────────────────
has_issues=false

if [ -n "$not_installed" ]; then
  has_issues=true
  warn "Formulae in Brewfile but NOT installed:"
  while IFS= read -r pkg; do
    fail "$pkg"
  done <<< "$not_installed"
  echo ""
fi

if [ -n "$untracked" ]; then
  has_issues=true
  warn "Installed formulae (leaves) NOT in Brewfile or a preset:"
  while IFS= read -r pkg; do
    warn "$pkg"
  done <<< "$untracked"
  echo ""
fi

if [ -n "$casks_missing" ]; then
  has_issues=true
  warn "Casks in Brewfile but NOT installed:"
  while IFS= read -r pkg; do
    fail "$pkg (cask)"
  done <<< "$casks_missing"
  echo ""
fi

if [ -n "$casks_untracked" ]; then
  has_issues=true
  warn "Installed casks NOT in Brewfile or a preset:"
  while IFS= read -r pkg; do
    warn "$pkg (cask)"
  done <<< "$casks_untracked"
  echo ""
fi

if [ -n "$DRIFT_BOTH" ]; then
  has_issues=true
  warn "Installed as a formula AND as a cask (keep one):"
  while IFS= read -r pkg; do
    warn "$pkg"
  done <<< "$DRIFT_BOTH"
  echo ""
fi

if [ "$has_issues" = false ]; then
  success "Brewfile is in sync with installed packages"
else
  info "Not for the repository? ./scripts/brew-audit.sh --ignore NAME   (cask:NAME for a cask)"
fi

# ── --fix: append untracked to Brewfile ───────────────────────────────────────
if $FIX; then
  echo ""
  if [ -z "$untracked" ] && [ -z "$casks_untracked" ]; then
    info "Nothing to add — Brewfile already covers all installed packages"
  else
    if [ -n "$untracked" ]; then
      echo "" >> "$BREWFILE"
      echo "# Added by brew-audit.sh $(date +%Y-%m-%d)" >> "$BREWFILE"
      while IFS= read -r pkg; do
        echo "brew \"$pkg\"" >> "$BREWFILE"
        success "Added to Brewfile: $pkg"
      done <<< "$untracked"
    fi
    if [ -n "$casks_untracked" ]; then
      echo "" >> "$BREWFILE"
      echo "# Casks added by brew-audit.sh $(date +%Y-%m-%d)" >> "$BREWFILE"
      while IFS= read -r pkg; do
        echo "cask \"$pkg\"" >> "$BREWFILE"
        success "Added to Brewfile (cask): $pkg"
      done <<< "$casks_untracked"
    fi
  fi
fi

# ── --install: install missing Brewfile packages ──────────────────────────────
if $INSTALL; then
  echo ""
  if [ -z "$not_installed" ] && [ -z "$casks_missing" ]; then
    info "All Brewfile packages are already installed"
  else
    info "Installing missing packages from Brewfile..."
    brew bundle install --file="$BREWFILE" --no-upgrade
    success "Done"
  fi
fi

# ── --make-preset: launch brewfile-maker to build a curated subset ────────────
if $MAKE_PRESET; then
  if [ -f "$SCRIPT_DIR/brewfile-maker.sh" ]; then
    exec bash "$SCRIPT_DIR/brewfile-maker.sh"
  else
    fail "brewfile-maker.sh not found in $SCRIPT_DIR"
    exit 1
  fi
fi

echo ""
