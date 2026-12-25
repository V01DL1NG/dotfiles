#!/usr/bin/env bash
# test-git-config.sh — tests for git-config.sh and repo ignore rules
# Runs git-config.sh from a temp copy of the repo with a temp HOME.
# Never touches the real ~/.gitconfig and never installs packages.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Stubs so the script never tries to install anything
mkdir -p "$TMP/bin"
printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/delta"
chmod +x "$TMP/bin/delta"

# new_sandbox <name> — fake fresh clone (only tracked files) plus empty HOME
new_sandbox() {
  REPO="$TMP/$1/repo"; FAKE_HOME="$TMP/$1/home"
  mkdir -p "$REPO" "$FAKE_HOME"
  mkdir -p "$REPO/setup" "$REPO/scripts/lib" "$REPO/config"
  cp "$REPO_ROOT/setup/git-config.sh" "$REPO/setup/"
  cp "$REPO_ROOT"/scripts/lib/*.sh "$REPO/scripts/lib/"
  if [ -f "$REPO_ROOT/config/gitconfig.template" ]; then
    cp "$REPO_ROOT/config/gitconfig.template" "$REPO/config/"
  fi
}

in_sandbox() {
  env -u GIT_CONFIG_GLOBAL HOME="$FAKE_HOME" XDG_CONFIG_HOME="$FAKE_HOME/.config" \
    GIT_CONFIG_NOSYSTEM=1 PATH="$TMP/bin:$PATH" "$@"
}

# ════════════════════════════════════════════════
section "fresh clone, existing identity"
new_sandbox fresh
printf '[user]\n\tname = Test User\n\temail = test@example.com\n' > "$FAKE_HOME/.gitconfig"
check "script succeeds" in_sandbox bash "$REPO/setup/git-config.sh"
check "repo gitconfig created" test -f "$REPO/config/gitconfig"
# shellcheck disable=SC2088  # ~ in label is intentional
eq "~/.gitconfig links to repo file" "$(readlink "$FAKE_HOME/.gitconfig")" "$REPO/config/gitconfig"
eq "aliases come from template" "$(in_sandbox git config --global alias.st)" "status --short --branch"
eq "delta pager set" "$(in_sandbox git config --global core.pager)" "delta"
eq "name preserved" "$(in_sandbox git config --global user.name)" "Test User"
eq "email preserved" "$(in_sandbox git config --global user.email)" "test@example.com"

# ════════════════════════════════════════════════
section "re-run keeps local edits"
printf '[alias]\n\tmine = log\n' >> "$REPO/config/gitconfig"
check "script succeeds" in_sandbox bash "$REPO/setup/git-config.sh"
eq "local alias kept" "$(in_sandbox git config --global alias.mine)" "log"

# ════════════════════════════════════════════════
section "fresh clone, no identity"
new_sandbox anonymous
check "script succeeds" in_sandbox bash "$REPO/setup/git-config.sh"
eq "no name invented" "$(in_sandbox git config --global user.name)" ""
eq "no email invented" "$(in_sandbox git config --global user.email)" ""

# ════════════════════════════════════════════════
section "dangling ~/.gitconfig link"
new_sandbox dangling
ln -s "$REPO/config/gitconfig" "$FAKE_HOME/.gitconfig"
check "script succeeds" in_sandbox bash "$REPO/setup/git-config.sh"
eq "settings restored" "$(in_sandbox git config --global alias.st)" "status --short --branch"

# ════════════════════════════════════════════════
section "repo hygiene"
cd "$REPO_ROOT" || exit 1
eq "no file is both tracked and ignored" "$(git ls-files -ci --exclude-standard)" ""
for f in roles/new-role.zsh dock/example.txt Brewfile.d/core Brewfile.d/dev config/gitconfig.template; do
  if git check-ignore -q --no-index "$f"; then fail "$f is ignored"; else pass "$f not ignored"; fi
done
for f in gitconfig ssh_config statusline-config.json \
         config/gitconfig config/ssh_config config/statusline-config.json \
         dock/work.txt dock/personal.txt Brewfile.d/mine \
         .claude/settings.local.json; do
  check "$f is ignored" git check-ignore -q --no-index "$f"
done

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
