#!/usr/bin/env bash
# test-touchid-sudo.sh — tests for touchid-sudo.sh
# Only runs on macOS; exits 0 on Linux with a skip message.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Skipping touchid-sudo tests (macOS only)"
  exit 0
fi

# ── Syntax check ──────────────────────────────────────────────────────────────
section "Syntax"

if bash -n "$REPO_ROOT/setup/touchid-sudo.sh" 2>/dev/null; then
  pass "bash -n touchid-sudo.sh"
else
  fail "bash -n touchid-sudo.sh — syntax error"
fi

# ── dry-run output ────────────────────────────────────────────────────────────
section "dry-run output"

dry_run_out() { bash "$REPO_ROOT/setup/touchid-sudo.sh" --dry-run 2>&1 || true; }
out="$(dry_run_out)"

# PAM config must use optional for pam_reattach
if echo "$out" | grep -q "optional.*pam_reattach.so"; then
  pass "dry-run: pam_reattach uses optional control flag"
else
  fail "dry-run: pam_reattach optional flag missing"
fi

# PAM config must use sufficient for pam_tid.so
if echo "$out" | grep -q "sufficient.*pam_tid.so"; then
  pass "dry-run: pam_tid.so uses sufficient control flag"
else
  fail "dry-run: pam_tid.so sufficient flag missing"
fi

# Plist must watch /private/tmp (not /tmp symlink)
if echo "$out" | grep -q "/private/tmp/.revert-touchid-sudo"; then
  pass "dry-run: plist WatchPaths uses /private/tmp resolved path"
else
  fail "dry-run: plist WatchPaths should use /private/tmp not /tmp"
fi

# Plist RunAtLoad must be false
if echo "$out" | grep -q "<false/>"; then
  pass "dry-run: plist RunAtLoad is false"
else
  fail "dry-run: plist RunAtLoad should be false"
fi

# The module is copied out of Homebrew's folder, which the user can change;
# sudo must load the copy
BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
if echo "$out" | grep -qx 'auth       optional       /Library/dotfiles/pam/pam_reattach.so'; then
  pass "dry-run: sudo loads the protected copy"
else
  fail "dry-run: sudo_local should load /Library/dotfiles/pam/pam_reattach.so"
fi
if echo "$out" | grep -E '^auth ' | grep -qF "${BREW_PREFIX:-/opt/homebrew}/"; then
  fail "dry-run: sudo_local must not load anything from Homebrew"
else
  pass "dry-run: sudo_local loads nothing from Homebrew"
fi
if echo "$out" | grep -qF "${BREW_PREFIX}/lib/pam/pam_reattach.so"; then
  pass "dry-run: says where the copy comes from"
else
  fail "dry-run: should name the Homebrew file it copies"
fi

# ── Arg parsing ───────────────────────────────────────────────────────────────
section "Arg parsing"

# Invalid arg should exit non-zero
if ! bash "$REPO_ROOT/setup/touchid-sudo.sh" --invalid-flag >/dev/null 2>&1; then
  pass "invalid flag exits non-zero"
else
  fail "invalid flag should exit non-zero"
fi

# --status exits 0 even when not installed
if bash "$REPO_ROOT/setup/touchid-sudo.sh" --status >/dev/null 2>&1; then
  pass "--status exits 0"
else
  fail "--status should exit 0"
fi

# --dry-run exits 0
if bash "$REPO_ROOT/setup/touchid-sudo.sh" --dry-run >/dev/null 2>&1; then
  pass "--dry-run exits 0"
else
  fail "--dry-run should exit 0"
fi

# ── The protection check ──────────────────────────────────────────────────────
section "what counts as protected"
# checked step by step: if mktemp failed, T must never become the current
# folder, because the cleanup below deletes it
T="$(mktemp -d)" || exit 1
T="$(cd "${T:?}" && pwd -P)" || exit 1
trap 'chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"' EXIT

# ask <bash code> — run it with the script loaded (nothing is installed)
ask() { bash -c 'TOUCHID_SOURCE_ONLY=1 . "$1"; set +e; eval "$2"' _ "$REPO_ROOT/setup/touchid-sudo.sh" "$1"; }
yes() { if ask "$2" >/dev/null 2>&1; then pass "$1"; else fail "$1"; fi; }
no()  { if ask "$2" >/dev/null 2>&1; then fail "$1"; else pass "$1"; fi; }

yes "a system file is protected" 'root_only /usr/bin/true'
echo x > "$T/mine"
no "a file you own is not" "root_only '$T/mine'"
no "a missing file is not" "root_only '$T/nothing'"
no "a path through a link is not" 'root_only /etc/hosts'
no "a relative path is not" 'cd /usr/bin && root_only true'
# every folder up to / counts; pretend owners and modes to test each rule
fake='_has_allow_acl() { return 1; }; _owner_mode() { case "$1" in "$BAD") echo "$AS" ;; *) echo "0 755" ;; esac; }'
yes "root-owned all the way up" "$fake; BAD=none AS=; root_only /usr/bin/true"
no "a parent owned by a user" "$fake; BAD=/usr AS='501 755'; root_only /usr/bin/true"
no "a group-writable parent" "$fake; BAD=/usr AS='0 775'; root_only /usr/bin/true"
no "a world-writable file" "$fake; BAD=/usr/bin/true AS='0 757'; root_only /usr/bin/true"
yes "a sticky, otherwise closed folder" "$fake; BAD=/usr AS='0 1755'; root_only /usr/bin/true"
no "an access list that allows changes" "$fake; BAD=none AS=; _has_allow_acl() { [ \"\$1\" = /usr ]; }; root_only /usr/bin/true"

# ── Install, with stand-ins for sudo and temp paths ───────────────────────────
section "install uses a protected copy"
cat > "$T/harness.sh" <<'HARNESS'
TOUCHID_SOURCE_ONLY=1 . "$1"
PAM_MODULE_DIR="$T/lib/dotfiles/pam"
PAM_SUDO_LOCAL="$T/etc/sudo_local"
DAEMON_PLIST="$T/etc/daemon.plist"
BACKUP_DIR="$T/backups"
brew_prefix() { echo "$T/brew"; }
brew() { echo "brew $*" >> "$T/brew.log"; }
launchctl() { [ "$1" = print ] && [ "${LOADED:-no}" = yes ]; }
plutil() { cat >/dev/null; }
# no root here: drop the ownership steps, run the rest as the test user
sudo() { echo "unexpected sudo: $*" >> "$T/sudo.raw"; return 1; }
as_root() {
  echo "$1" >> "$T/sudo.raw"
  local cmd="${1##*/}"; shift
  echo "$cmd $*" >> "$T/sudo.log"
  case "$cmd" in
    chown) ;;
    launchctl)
      case "$1" in
        bootstrap)
          echo x >> "$T/boots"
          [ "$(wc -l < "$T/boots")" -gt "${BOOT_FAILS:-0}" ] ;;
        bootout) [ -z "${BOOTOUT_FAILS:-}" ] ;;
      esac ;;
    install) mkdir -p "${@: -1}" ;;
    *) "$cmd" "$@" ;;
  esac
}
sleep() { :; }
root_only() { [ "${ROOT_ONLY:-yes}" = yes ]; }
"$2"
HARNESS
run_cmd_in_harness() {
  T="$T" ROOT_ONLY="${ROOT_ONLY:-yes}" LOADED="${LOADED:-no}" \
    BOOT_FAILS="${BOOT_FAILS:-0}" BOOTOUT_FAILS="${BOOTOUT_FAILS:-}" bash "$T/harness.sh" "$REPO_ROOT/setup/touchid-sudo.sh" "$1" >"$T/out" 2>&1
}
reset_fake() {
  chmod -R u+w "$T" 2>/dev/null; rm -rf "$T/lib" "$T/etc" "$T/brew" "$T/backups" "$T/sudo.log" "$T/sudo.raw" "$T/boots"
  mkdir -p "$T/etc" "$T/brew/lib/pam"; printf 'MODULE-v1' > "$T/brew/lib/pam/pam_reattach.so"
}
ok() { if eval "$2" >/dev/null 2>&1; then pass "$1"; else fail "$1"; fi; }
copy="$T/lib/dotfiles/pam/pam_reattach.so"

reset_fake
ok "install succeeds" 'run_cmd_in_harness cmd_install'
ok "the module is copied" 'cmp -s "$copy" "$T/brew/lib/pam/pam_reattach.so"'
ok "the copy is read-only" '[ "$(/usr/bin/stat -f %Lp "$copy")" = 444 ]'
ok "sudo_local loads the copy" 'grep -qx "auth       optional       $copy" "$T/etc/sudo_local"'
ok "sudo_local keeps Touch ID" 'grep -q "sufficient.*pam_tid.so" "$T/etc/sudo_local"'
ok "root is never handed the Homebrew file" '! grep -qF "$T/brew/" "$T/sudo.log"'
ok "root never copies a file you could swap" '! grep -qE "^cp " "$T/sudo.log"'
ok "the copy is given to root" 'grep -q "^chown root:wheel $copy" "$T/sudo.log"'
ok "root runs only system commands, by full path" '[ -s "$T/sudo.raw" ] && ! grep -vqE "^(/bin|/usr/bin|/usr/sbin)/[a-z]+$" "$T/sudo.raw"'
ok "only as_root calls sudo" '[ "$(grep -vE "^[[:space:]]*#" "$REPO_ROOT/setup/touchid-sudo.sh" | grep -cE "(^|[;&|(] *|  )(/usr/bin/)?sudo +[\"\$a-z/-]")" -le 2 ] && grep -qF "as_root() { /usr/bin/sudo \"\$@\"; }" "$REPO_ROOT/setup/touchid-sudo.sh"'
ok "no half-written files are left" '[ -z "$(find "$T/lib" "$T/etc" -name "*.new")" ]'
printf 'MODULE-v2' > "$T/brew/lib/pam/pam_reattach.so"
ok "running it again updates the copy" 'run_cmd_in_harness cmd_install && [ "$(cat "$copy")" = MODULE-v2 ]'

reset_fake; echo old-config > "$T/etc/sudo_local"
ok "an unprotected folder stops the install" '! ROOT_ONLY=no run_cmd_in_harness cmd_install'
ok "and sudo_local is left as it was" '[ "$(cat "$T/etc/sudo_local")" = old-config ]'

section "a daemon that is already loaded"
reset_fake; run_cmd_in_harness cmd_install; rm "$T/sudo.log"
ok "setup can run again" 'LOADED=yes run_cmd_in_harness cmd_install'
ok "without loading the daemon twice" '! grep -q "^launchctl bootstrap" "$T/sudo.log"'
ok "and still switches to the copy" 'grep -qF "$copy" "$T/etc/sudo_local"'
reset_fake; run_cmd_in_harness cmd_install
ok "a daemon that is not loaded gets loaded" 'grep -q "^launchctl bootstrap" "$T/sudo.log"'
LOADED=yes run_cmd_in_harness cmd_status
ok "status sees a loaded daemon" 'grep -q "LaunchDaemon installed and loaded" "$T/out"'
LOADED=yes run_cmd_in_harness cmd_revert
ok "revert unloads it" 'grep -q "^launchctl bootout" "$T/sudo.log"'

# what an old --revert leaves behind: the file gone, the daemon still loaded.
# Without the file there is no emergency revert after a restart.
section "a loaded daemon whose file is gone"
reset_fake
ok "setup succeeds" 'LOADED=yes run_cmd_in_harness cmd_install'
ok "the daemon file is written again" 'grep -q "com.dotfiles.touchid-sudo-revert" "$T/etc/daemon.plist"'
ok "the old one is unloaded first" 'grep -qx "launchctl bootout system/com.dotfiles.touchid-sudo-revert" "$T/sudo.log"'
ok "and the new one loaded" '[ "$(grep -nm1 "^launchctl bootstrap" "$T/sudo.log" | cut -d: -f1)" -gt "$(grep -nm1 "^launchctl bootout" "$T/sudo.log" | cut -d: -f1)" ]'
rm "$T/etc/daemon.plist" "$T/sudo.log"
LOADED=yes run_cmd_in_harness cmd_revert
ok "revert unloads it even without the file" 'grep -qx "launchctl bootout system/com.dotfiles.touchid-sudo-revert" "$T/sudo.log"'

section "reloading the daemon can take a few tries"
reset_fake
ok "a first failure is retried" 'LOADED=yes BOOT_FAILS=2 run_cmd_in_harness cmd_install && grep -qF "$copy" "$T/etc/sudo_local"'
reset_fake; echo old-config > "$T/etc/sudo_local"
ok "if it never loads, setup stops" '! BOOT_FAILS=99 run_cmd_in_harness cmd_install'
ok "before sudo_local is changed" '[ "$(cat "$T/etc/sudo_local")" = old-config ]'
ok "and says the emergency revert is not available" 'grep -qi "emergency revert is not available" "$T/out"'

section "status tells the truth about the daemon"
reset_fake; run_cmd_in_harness cmd_install; rm "$T/etc/daemon.plist"
LOADED=yes run_cmd_in_harness cmd_status
ok "loaded without its file is a warning" 'grep -q "file is missing" "$T/out" && ! grep -q "✓.*LaunchDaemon" "$T/out"'
ok "with sudo_local present it says what to run" 'grep -q "after a restart.*setup/touchid-sudo.sh" "$T/out"'
rm "$T/etc/sudo_local"; LOADED=yes run_cmd_in_harness cmd_status
ok "after a revert it says it is only a leftover" 'grep -q "left over" "$T/out"'
reset_fake; run_cmd_in_harness cmd_install; echo changed >> "$T/etc/daemon.plist"
LOADED=yes run_cmd_in_harness cmd_status
ok "an out-of-date file is a warning" 'grep -q "out of date" "$T/out"'
reset_fake; run_cmd_in_harness cmd_install; run_cmd_in_harness cmd_status
ok "a file that is not loaded is a warning" 'grep -q "installed but not loaded" "$T/out"'

section "status tells the truth about modules"
reset_fake
printf 'auth       optional       %s\n' "$T/nowhere/pam_reattach.so" > "$T/etc/sudo_local"
ROOT_ONLY=no run_cmd_in_harness cmd_status
ok "a missing module is called missing" 'grep -q "nowhere.*is missing" "$T/out" && ! grep -q "can be changed" "$T/out"'
printf 'session    optional       %s\n' "$T/brew/lib/pam/pam_reattach.so" > "$T/etc/sudo_local"
ROOT_ONLY=no run_cmd_in_harness cmd_status
ok "every kind of line is checked" 'grep -q "can be changed without admin rights" "$T/out"'

section "revert cleans up after a failed setup"
reset_fake; run_cmd_in_harness cmd_install
for f in "$T/etc/sudo_local" "$T/etc/daemon.plist" "$copy"; do : > "$f.new"; done
ok "revert succeeds" 'run_cmd_in_harness cmd_revert'
ok "no half-written files remain" '[ -z "$(find "$T/lib" "$T/etc" -name "*.new" 2>/dev/null)" ]'
ok "the module folders are gone" '[ ! -e "$T/lib/dotfiles" ]'
reset_fake; mkdir -p "$T/lib/dotfiles/pam"
ok "empty folders are removed even with no module" 'run_cmd_in_harness cmd_revert && [ ! -e "$T/lib/dotfiles" ]'
reset_fake; run_cmd_in_harness cmd_install
LOADED=yes BOOTOUT_FAILS=1 run_cmd_in_harness cmd_revert
ok "a failed unload is not reported as done" 'grep -q "could not unload" "$T/out" && ! grep -q "LaunchDaemon unloaded" "$T/out"'

section "not as root"
no "refuses to run as root" '_uid() { echo 0; }; require_not_root'
yes "runs as an ordinary user" '_uid() { echo 501; }; require_not_root'

section "status and revert"
reset_fake
printf 'auth       optional       %s\nauth       sufficient     pam_tid.so\n' "$T/brew/lib/pam/pam_reattach.so" > "$T/etc/sudo_local"
ROOT_ONLY=no run_cmd_in_harness cmd_status
ok "status warns about a module you can change" 'grep -q "can be changed without admin rights" "$T/out"'
ok "and says what to run" 'grep -q "setup/touchid-sudo.sh" "$T/out"'
reset_fake; run_cmd_in_harness cmd_install; run_cmd_in_harness cmd_status
ok "status is quiet about a protected copy" '! grep -q "can be changed without admin rights" "$T/out"'
printf 'MODULE-v2' > "$T/brew/lib/pam/pam_reattach.so"; run_cmd_in_harness cmd_status
ok "status notices a newer module in Homebrew" 'grep -q "Homebrew has a different" "$T/out"'
ok "revert succeeds" 'run_cmd_in_harness cmd_revert'
ok "revert removes sudo_local and the copy" '[ ! -e "$T/etc/sudo_local" ] && [ ! -e "$copy" ]'

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
echo ""

[ "$FAIL" -eq 0 ]
