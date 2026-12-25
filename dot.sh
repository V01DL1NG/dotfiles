#!/usr/bin/env bash
# ============================================================================
# dot.sh — one menu for everything this repository manages
#
# Usage:
#   ./dot.sh            # pick with fzf (a numbered list without it)
#   ./dot.sh --list     # print the items and their state, run nothing
#
# It does nothing by itself: each item runs a script you can also run by hand.
# Bash 3.2 is enough, so it works on a Mac before anything is installed.
# ============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PAM_FILE="${DOT_PAM_FILE:-/etc/pam.d/sudo_local}"

PURPLE='\033[38;2;105;48;122m'
LAVENDER='\033[38;2;239;220;249m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "  ${LAVENDER}${1}${RESET}"; }
success() { echo -e "  ${GREEN}✓${RESET}  ${1}"; }
warn()    { echo -e "  ${YELLOW}!${RESET}  ${1}"; }
error()   { echo -e "  ${RED}✗${RESET}  ${1}" >&2; }
header()  { echo -e "\n${BOLD}${PURPLE}${1}${RESET}"; }

# key | label | what runs
ITEMS="update|Update dotfiles and tools|./update.sh
doctor|Check health|./doctor.sh
tests|Run the test suite|./test.sh
theme|Theme|./choose-profile.sh
roles|Roles|./role.sh apply
tools|Terminal tools|./setup/tools-config.sh
git|Git|./setup/git-config.sh
tmux|tmux|./setup/tmux-config.sh
nvim|Neovim|./setup/nvim-config.sh
ssh|SSH|./setup/ssh-config.sh
fonts|Fonts|./setup/font-config.sh
brewfile|Brewfile presets|./scripts/brewfile-maker.sh
player|Media player (mmm)|./update.sh add player
spotify|Spotify sign-in|./setup/spotify-config.sh
macos|macOS settings|./setup/macos-defaults.sh
dock|Dock|./setup/dock-config.sh
rectangle|Window shortcuts (Rectangle)|./setup/rectangle-config.sh
karabiner|Karabiner|./setup/karabiner-config.sh
touchid|Touch ID for sudo|./setup/touchid-sudo.sh"

links_here() { [ -L "$1" ] && case "$(readlink "$1")" in "$ROOT"/*) true ;; *) false ;; esac; }

# "ok" set up, "no" not set up, "" when there is no cheap and sure way to tell
state_of() { # <key>
  local t
  case "$1" in
    theme)     [ -f "$HOME/.config/dotfiles/state" ] && echo ok || echo no ;;
    roles)     grep -q '^# >>> role:' "$HOME/.zshrc" 2>/dev/null && echo ok || echo no ;;
    tools)     for t in fzf bat lazygit btop; do command -v "$t" >/dev/null 2>&1 || { echo no; return; }; done; echo ok ;;
    git)       links_here "$HOME/.gitconfig" && echo ok || echo no ;;
    tmux)      links_here "$HOME/.tmux.conf" && echo ok || echo no ;;
    nvim)      links_here "$HOME/.config/nvim/init.lua" && echo ok || echo no ;;
    ssh)       links_here "$HOME/.ssh/config" && echo ok || echo no ;;
    karabiner) links_here "$HOME/.config/karabiner" && echo ok || echo no ;;
    player)    [ -x "$HOME/.local/bin/mmm" ] && echo ok || echo no ;;
    spotify)   [ -s "$HOME/.cache/spotify-player/credentials.json" ] && echo ok || echo no ;;
    dock)      { [ -f "$ROOT/dock/work.txt" ] || [ -f "$ROOT/dock/personal.txt" ]; } && echo ok || echo no ;;
    touchid)   grep -q '^auth.*pam_tid' "$PAM_FILE" 2>/dev/null && echo ok || echo no ;;
  esac
}

# one line per item: key <tab> what is shown
menu_lines() {
  local key label cmd mark
  while IFS='|' read -r key label cmd; do
    case "$(state_of "$key")" in
      ok) mark="${GREEN}✓${RESET}" ;;
      no) mark="·" ;;
      *)  mark=" " ;;
    esac
    printf "%s\t%b ${LAVENDER}%-30s${RESET} %s\n" "$key" "$mark" "$label" "$cmd"
  done <<<"$ITEMS"
}

have_fzf() { command -v fzf >/dev/null 2>&1; }

# Prints the chosen lines. Without fzf the answer is numbers, as elsewhere here.
choose() { # <prompt> <header>; lines "key<tab>shown" on stdin
  local lines=() line n answer
  if have_fzf; then
    fzf --multi --ansi --delimiter='\t' --with-nth=2.. --reverse --height=90% \
        --prompt "$1 > " --header "$2"
    return
  fi
  while IFS= read -r line; do lines+=("$line"); done
  n=0
  for line in "${lines[@]}"; do
    n=$((n + 1)); printf '  %2d) %b\n' "$n" "${line#*$'\t'}" >&2
  done
  printf '\n  Numbers separated by spaces, or Enter to leave: ' >&2
  read -r answer <&3 || return 1   # 3 is the script's own input, not the list
  [ -n "$answer" ] || return 1
  for n in $answer; do
    case "$n" in *[!0-9]*|'') continue ;; esac
    [ "$n" -ge 1 ] && [ "$n" -le "${#lines[@]}" ] && printf '%s\n' "${lines[$((n - 1))]}"
  done
}

# bash 4+ when there is one; some of the scripts need it
the_bash() {
  local b
  for b in /opt/homebrew/bin/bash /usr/local/bin/bash; do
    [ -x "$b" ] && { echo "$b"; return; }
  done
  command -v bash
}

run_script() { # <script> [arguments]
  if [ -n "${DOT_PRINT_ONLY:-}" ]; then echo "RUN $*"; return 0; fi
  "$(the_bash)" "$ROOT/$1" "${@:2}"
}

pick_roles() {
  local f name chosen
  chosen="$(for f in "$ROOT"/roles/*.zsh; do
      name="$(basename "$f" .zsh)"; printf '%s\t%s\n' "$name" "$name"
    done | choose "roles" "Tab to mark · Enter to apply · Esc to leave")" || return 0
  while IFS=$'\t' read -r name _; do
    [ -z "$name" ] || run_script role.sh apply "$name" <&3 || warn "role $name was not applied"
  done <<<"$chosen"
}

pick_preset() {
  local f name chosen
  chosen="$(for f in "$ROOT"/Brewfile.d/*; do
      name="$(basename "$f")"; printf '%s\t%s\n' "$name" "$name"
    done | choose "preset" "Enter to edit a preset · Esc to leave")" || return 0
  name="${chosen%%$'\t'*}"; name="${name%%$'\n'*}"
  [ -z "$name" ] || run_script scripts/brewfile-maker.sh "$name"
}

run_item() { # <key>
  local key label cmd
  while IFS='|' read -r key label cmd; do
    [ "$key" = "$1" ] || continue
    header "$label"
    case "$key" in
      roles)    pick_roles ;;
      brewfile) pick_preset ;;
      player)   run_script update.sh add player ;;
      *)        run_script "${cmd#./}" ;;
    esac
    return
  done <<<"$ITEMS"
  return 1
}

banner() {
  echo -e "${BOLD}${PURPLE}╔══════════════════════════════════════════════════╗${RESET}"
  echo -e "${BOLD}${PURPLE}║           Dotfiles                               ║${RESET}"
  echo -e "${BOLD}${PURPLE}║           Manage this Mac                        ║${RESET}"
  echo -e "${BOLD}${PURPLE}╚══════════════════════════════════════════════════╝${RESET}"
}

main() {
  local chosen key keys
  case "${1:-}" in
    --list) menu_lines | cut -f2-; return 0 ;;
    '') ;;
    *) error "usage: dot.sh [--list]"; return 1 ;;
  esac
  [ -t 0 ] || [ -n "${DOT_NO_TTY_CHECK:-}" ] || { error "run this in a terminal, or use --list"; return 1; }
  exec 3<&0
  while :; do
    [ -n "${DOT_PRINT_ONLY:-}" ] || clear 2>/dev/null
    banner
    chosen="$(menu_lines | choose "dot" "Tab to mark · Enter to run · Esc to leave   ✓ set up  · not yet")" || break
    [ -n "$chosen" ] || break
    keys="$(cut -f1 <<<"$chosen")"
    # in the order of the menu, one after another; a failure does not stop the rest
    for key in $keys; do
      run_item "$key" || warn "that did not finish"
    done
    [ -z "${DOT_PRINT_ONLY:-}" ] || break
    printf '\n  Press Enter to go back to the menu. '
    read -r _ || break
  done
}

main "$@"
