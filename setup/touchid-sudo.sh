#!/usr/bin/env bash
# ============================================================================
# touchid-sudo.sh — enable TouchID for sudo (iTerm2 + tmux)
#
# Usage:
#   ./setup/touchid-sudo.sh              # install
#   ./setup/touchid-sudo.sh --revert     # clean uninstall (requires working sudo)
#   ./setup/touchid-sudo.sh --status     # show current state
#   ./setup/touchid-sudo.sh --dry-run    # show what would be written, no changes
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=scripts/lib/platform.sh
. "$REPO_ROOT/scripts/lib/platform.sh"

# ── Colors ────────────────────────────────────────────────────────────────────
BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
RESET='\033[0m'

info()    { echo -e "  ${CYAN}${1}${RESET}"; }
success() { echo -e "  ${GREEN}✓${RESET}  ${1}"; }
warn()    { echo -e "  ${YELLOW}!${RESET}  ${1}"; }
error()   { echo -e "  ${RED}✗${RESET}  ${1}" >&2; }
header()  { echo -e "\n${BOLD}${1}${RESET}"; }

# ── macOS guard ───────────────────────────────────────────────────────────────
if [ "$DOTFILES_OS" != "macos" ]; then
  info "Skipping TouchID sudo setup (macOS only)"
  exit 0
fi

# ── Arg parsing ───────────────────────────────────────────────────────────────
# With TOUCHID_SOURCE_ONLY=1 the file only defines functions (for tests), and no
# command is ever chosen
COMMAND="none"
if [ "${TOUCHID_SOURCE_ONLY:-}" != "1" ]; then
  case "${1:-}" in
    --revert)   COMMAND="revert" ;;
    --status)   COMMAND="status" ;;
    --dry-run)  COMMAND="dry-run" ;;
    "")         COMMAND="install" ;;
    *)
      echo "Usage: $0 [--revert|--status|--dry-run]" >&2
      exit 1
      ;;
  esac
fi

# ── Helpers ───────────────────────────────────────────────────────────────────
BACKUP_DIR="$HOME/.dotfiles-backups"
DAEMON_LABEL="com.dotfiles.touchid-sudo-revert"
DAEMON_PLIST="/Library/LaunchDaemons/${DAEMON_LABEL}.plist"
PAM_SUDO_LOCAL="/etc/pam.d/sudo_local"
# sudo loads this module as root, so it must live where only root can change it.
# Homebrew's folder belongs to the user. /Library is root's on Apple silicon and
# Intel alike (/usr/local is Homebrew's, and yours, on Intel).
PAM_MODULE_DIR="/Library/dotfiles/pam"

brew_prefix() {
  brew --prefix 2>/dev/null
}

pam_reattach_path() {
  echo "$(brew_prefix)/lib/pam/pam_reattach.so"
}

installed_module() {
  echo "${PAM_MODULE_DIR}/pam_reattach.so"
}

# "owner-uid mode" of a path
_owner_mode() { /usr/bin/stat -f '%u %Lp' "$1"; }
# does an access list let someone change it?
# (a list that cannot be read counts as one)
_has_allow_acl() {
  local listing
  listing="$(/bin/ls -lde "$1")" || return 0
  grep -qE '^ *[0-9]+: .* allow ' <<< "$listing"
}

# root_only <absolute path> — can only root change it? True when it and every
# folder up to / is root's, closed to group and others, and not a link
root_only() {
  local path="$1" owner mode
  case "$path" in /*) ;; *) return 1 ;; esac
  while :; do
    if [ ! -e "$path" ] || [ -L "$path" ]; then return 1; fi
    read -r owner mode <<< "$(_owner_mode "$path")"
    [ "$owner" = 0 ] || return 1
    [ $(( 8#$mode & 8#022 )) -eq 0 ] || return 1
    if _has_allow_acl "$path"; then return 1; fi
    [ "$path" = / ] && return 0
    path="$(dirname "$path")"
  done
}

# Everything run as root goes through here, by full path: a name alone would be
# looked up in your PATH, which holds folders you can change
as_root() { /usr/bin/sudo "$@"; }

_uid() { /usr/bin/id -u; }
require_not_root() {
  [ "$(_uid)" != 0 ] && return 0
  error "Run this as yourself, not with sudo: it asks for sudo when it needs it"
  return 1
}

# sudo_write <destination> <mode> — stdin becomes a root-owned file, replaced in
# one step. The input is read as you, never as root, and nothing passes through
# a file you could swap before root reads it.
sudo_write() {
  as_root /usr/bin/tee "$1.new" >/dev/null
  as_root /usr/sbin/chown root:wheel "$1.new"
  as_root /bin/chmod "$2" "$1.new"
  as_root /bin/mv -f "$1.new" "$1"
}

# "launchctl list" without root sees only your own services, so it never finds
# this one; "print system/…" does
daemon_loaded() { launchctl print "system/${DAEMON_LABEL}" >/dev/null 2>&1; }
# is the installed file the one this script would write?
daemon_file_current() { [ -f "$DAEMON_PLIST" ] && plist_content | cmp -s - "$DAEMON_PLIST"; }
# launchd can refuse for a moment right after the old one was unloaded
load_daemon() {
  local try
  for try in 1 2 3 4 5; do
    as_root /bin/launchctl bootstrap system "$DAEMON_PLIST" && return 0
    sleep 1
  done
  return 1
}

plist_content() {
  cat <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${DAEMON_LABEL}</string>
    <key>WatchPaths</key>
    <array>
        <string>/private/tmp/.revert-touchid-sudo</string>
    </array>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/sh</string>
        <string>-c</string>
        <string>rm -f ${PAM_SUDO_LOCAL} /private/tmp/.revert-touchid-sudo</string>
    </array>
    <key>RunAtLoad</key>
    <false/>
</dict>
</plist>
EOF
}

sudo_local_content() {
  cat <<EOF
# sudo_local — managed by touchid-sudo.sh
# Emergency revert (no sudo needed): touch /tmp/.revert-touchid-sudo
auth       optional       $(installed_module)
auth       sufficient     pam_tid.so
EOF
}

# ── dry-run ───────────────────────────────────────────────────────────────────
cmd_dry_run() {
  header "TouchID sudo — dry run (no changes made)"

  echo ""
  info "Would copy $(pam_reattach_path)"
  info "      to $(installed_module)  (root:wheel, read-only)"

  echo ""
  info "Would write to: ${PAM_SUDO_LOCAL}"
  echo "────────────────────────────────────────────"
  sudo_local_content
  echo "────────────────────────────────────────────"

  echo ""
  info "Would write to: ${DAEMON_PLIST}"
  echo "────────────────────────────────────────────"
  plist_content
  echo "────────────────────────────────────────────"
}

# ── status ────────────────────────────────────────────────────────────────────
cmd_status() {
  header "TouchID sudo — status"

  echo ""
  if [ -f "$PAM_SUDO_LOCAL" ]; then
    success "sudo_local installed at ${PAM_SUDO_LOCAL}"
    echo ""
    cat "$PAM_SUDO_LOCAL"
    echo ""
  else
    warn "sudo_local not installed (${PAM_SUDO_LOCAL} missing)"
  fi

  local reattach_path
  reattach_path="$(pam_reattach_path)"
  if [ -f "$reattach_path" ]; then
    success "pam_reattach.so found at ${reattach_path}"
  else
    warn "pam_reattach.so not found at ${reattach_path} — run: brew install pam-reattach"
  fi

  # whatever sudo_local loads by full path must be there, and be root's alone
  if [ -f "$PAM_SUDO_LOCAL" ]; then
    local module
    while read -r module; do
      [ -n "$module" ] || continue
      if [ ! -e "$module" ]; then
        warn "sudo_local names ${module}, which is missing"
        warn "  fix it: ./setup/touchid-sudo.sh"
      elif root_only "$module"; then
        success "sudo loads a protected module: ${module}"
      else
        warn "sudo loads ${module}, which can be changed without admin rights"
        warn "  fix it: ./setup/touchid-sudo.sh"
      fi
    done <<< "$(awk '$1 !~ /^#/ && $3 ~ /^\// { print $3 }' "$PAM_SUDO_LOCAL")"
  fi
  if [ -f "$(installed_module)" ] && [ -f "$reattach_path" ] &&
     ! cmp -s "$(installed_module)" "$reattach_path"; then
    warn "Homebrew has a different pam_reattach.so — run ./setup/touchid-sudo.sh to update the copy"
  fi

  if daemon_loaded && daemon_file_current; then
    success "LaunchDaemon installed and loaded (${DAEMON_LABEL})"
  elif daemon_loaded; then
    local problem="its file is missing"
    [ -f "$DAEMON_PLIST" ] && problem="its file is out of date"
    if [ -f "$PAM_SUDO_LOCAL" ]; then
      warn "LaunchDaemon is loaded, but ${problem}: the emergency revert may be gone"
      warn "  after a restart — run ./setup/touchid-sudo.sh"
    else
      warn "LaunchDaemon is loaded, but ${problem}. It is left over from an earlier"
      warn "  setup; sudo_local is not installed, so nothing depends on it"
    fi
  elif [ -f "$DAEMON_PLIST" ]; then
    warn "LaunchDaemon installed but not loaded — run ./setup/touchid-sudo.sh"
  else
    warn "LaunchDaemon not installed"
  fi

  echo ""
  info "To test sudo:  sudo echo ok"
}

# ── install ───────────────────────────────────────────────────────────────────
cmd_install() {
  header "TouchID sudo — install"
  echo ""

  # Step 1: install pam-reattach if needed
  local reattach_path
  reattach_path="$(pam_reattach_path)"
  if [ ! -f "$reattach_path" ]; then
    info "Installing pam-reattach via Homebrew..."
    brew install pam-reattach
  fi

  # Step 2: verify path exists (abort before touching anything)
  if [ ! -f "$reattach_path" ]; then
    error "pam_reattach.so not found at ${reattach_path} after install — aborting"
    exit 1
  fi
  success "pam_reattach.so found at ${reattach_path}"

  # Copy it where only root can change it. You trust Homebrew's file as it is now.
  local module
  module="$(installed_module)"
  info "Copying it to ${module} (needs sudo)..."
  as_root /usr/bin/install -d -o root -g wheel -m 755 "$(dirname "$PAM_MODULE_DIR")"
  as_root /usr/bin/install -d -o root -g wheel -m 755 "$PAM_MODULE_DIR"
  if ! root_only "$PAM_MODULE_DIR"; then
    error "${PAM_MODULE_DIR}, or a folder above it, can be changed without admin rights — aborting"
    exit 1
  fi
  sudo_write "$module" 444 < "$reattach_path"
  if ! root_only "$module" || ! cmp -s "$reattach_path" "$module"; then
    error "The copy at ${module} is not protected or not complete — aborting"
    exit 1
  fi
  success "Protected copy in place: ${module}"

  # Step 3: install LaunchDaemon (emergency revert — must happen before PAM change)
  # "loaded" is not enough: without its file the daemon is gone after a restart
  if daemon_loaded && daemon_file_current; then
    success "LaunchDaemon already installed and loaded"
  else
    info "Installing emergency revert LaunchDaemon..."
    if ! plist_content | plutil -lint - >/dev/null 2>&1; then
      error "LaunchDaemon plist failed validation — aborting"
      exit 1
    fi
    plist_content | sudo_write "$DAEMON_PLIST" 644
    if daemon_loaded; then
      as_root /bin/launchctl bootout "system/${DAEMON_LABEL}" || true
    fi
    if ! load_daemon; then
      error "The LaunchDaemon did not load, so the emergency revert is not available."
      error "sudo_local was not changed. Run this again, or restart and then run it."
      exit 1
    fi
    success "LaunchDaemon installed and loaded"
  fi

  # Step 4: backup existing sudo_local if present
  mkdir -p "$BACKUP_DIR"
  if [ -f "$PAM_SUDO_LOCAL" ]; then
    cp "$PAM_SUDO_LOCAL" "$BACKUP_DIR/sudo_local.bak"
    info "Backed up existing sudo_local to ${BACKUP_DIR}/sudo_local.bak"
  fi

  # Step 5: write sudo_local beside the real one, check it, then move it in
  local new_pam="${PAM_SUDO_LOCAL}.new"
  sudo_local_content | as_root /usr/bin/tee "$new_pam" >/dev/null
  as_root /usr/sbin/chown root:wheel "$new_pam"
  as_root /bin/chmod 644 "$new_pam"

  if ! grep -qF "$(installed_module)" "$new_pam" ||
     ! grep -q "optional.*pam_reattach.so" "$new_pam" ||
     ! grep -q "sufficient.*pam_tid.so" "$new_pam"; then
    as_root /bin/rm -f "$new_pam"
    error "Content verification failed — sudo_local was not changed"
    exit 1
  fi

  as_root /bin/mv -f "$new_pam" "$PAM_SUDO_LOCAL"

  # Step 6: verify post-copy content
  if ! grep -q "optional.*pam_reattach.so" "$PAM_SUDO_LOCAL"; then
    error "Post-copy verification failed — triggering emergency revert"
    touch /tmp/.revert-touchid-sudo
    exit 1
  fi
  if ! grep -q "sufficient.*pam_tid.so" "$PAM_SUDO_LOCAL"; then
    error "Post-copy verification failed — triggering emergency revert"
    touch /tmp/.revert-touchid-sudo
    exit 1
  fi

  success "sudo_local written and verified"

  # Step 7: print success + emergency instructions
  print_success
}

# ── revert ────────────────────────────────────────────────────────────────────
cmd_revert() {
  header "TouchID sudo — revert"
  echo ""
  warn "This requires working sudo."
  echo ""

  # sudo_local goes first: nothing may name the module once it is gone
  if [ -f "$PAM_SUDO_LOCAL" ]; then
    as_root /bin/rm -f "$PAM_SUDO_LOCAL"
    success "Removed ${PAM_SUDO_LOCAL}"
  else
    info "sudo_local not present — nothing to remove"
  fi

  # a setup that stopped part way can leave these
  local leftover
  for leftover in "$PAM_SUDO_LOCAL.new" "$(installed_module).new" "$DAEMON_PLIST.new"; do
    if [ -e "$leftover" ]; then as_root /bin/rm -f "$leftover"; fi
  done

  if [ -f "$(installed_module)" ]; then
    as_root /bin/rm -f "$(installed_module)"
    success "Removed $(installed_module)"
  fi
  if [ -d "$PAM_MODULE_DIR" ]; then
    as_root /bin/rmdir "$PAM_MODULE_DIR" "$(dirname "$PAM_MODULE_DIR")" 2>/dev/null || true
  fi

  if daemon_loaded; then
    if as_root /bin/launchctl bootout "system/${DAEMON_LABEL}"; then
      success "LaunchDaemon unloaded"
    else
      warn "could not unload the LaunchDaemon — it goes away at the next restart"
    fi
  fi

  if [ -f "$DAEMON_PLIST" ]; then
    as_root /bin/rm -f "$DAEMON_PLIST"
    success "Removed ${DAEMON_PLIST}"
  fi

  echo ""
  success "Reverted. Run: sudo echo ok — to confirm sudo is clean"
}

# ── post-install message ──────────────────────────────────────────────────────
print_success() {
  echo ""
  success "TouchID sudo installed."
  echo ""
  info "To test:"
  echo "    Native terminal:  sudo echo ok"
  echo "    tmux session:     open a new tmux window, then: sudo echo ok"
  echo ""
  echo -e "  ${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
  echo -e "  ${RED}${BOLD}EMERGENCY REVERT — no sudo, no osascript, no GUI needed:${RESET}"
  echo "    touch /tmp/.revert-touchid-sudo"
  echo ""
  echo "    Works even with completely broken sudo."
  echo "    If nothing happens in 30s:"
  echo "    launchctl kickstart system/${DAEMON_LABEL}"
  echo ""
  echo "  Clean uninstall (when sudo is working):"
  echo "    ./setup/touchid-sudo.sh --revert"
  echo -e "  ${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
  echo ""
}

# ── Main dispatch ─────────────────────────────────────────────────────────────
if [ "${TOUCHID_SOURCE_ONLY:-}" = "1" ]; then
  return 0
fi
require_not_root || exit 1
case "$COMMAND" in
  install)  cmd_install ;;
  revert)   cmd_revert ;;
  status)   cmd_status ;;
  dry-run)  cmd_dry_run ;;
esac
