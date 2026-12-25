#!/usr/bin/env bash
# test-karabiner-config.sh — setup/karabiner-config.sh against a throwaway
# HOME: the real ~/.config/karabiner is never touched.
set -uo pipefail
REPO_ROOT="$(dirname "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")"
PASS=0; FAIL=0
pass()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()  { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
check() { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()    { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

CONF="$REPO_ROOT/config/karabiner/karabiner.json"
TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "${TMP:?}"' EXIT
mkdir -p "$TMP/home/.config/karabiner" "$TMP/Karabiner-Elements.app" "$TMP/bin"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/bin/sh\necho "launchctl $*" >> "$HOME/calls"\n' > "$TMP/bin/launchctl"; chmod +x "$TMP/bin/launchctl"
echo '{"old":true}' > "$TMP/home/.config/karabiner/karabiner.json"
run() { env HOME="$TMP/home" PATH="$TMP/bin:$PATH" _DOTFILES_FORCE_OS=macos DOTFILES_KARABINER_APP="$TMP/Karabiner-Elements.app" bash "$REPO_ROOT/setup/karabiner-config.sh" "$@"; }
target="$TMP/home/.config/karabiner"

# the config itself
if command -v jq >/dev/null 2>&1; then
  check "karabiner.json is valid JSON" jq -e . "$CONF"
  eq "keyboard type is ISO" "$(jq -r '.profiles[0].virtual_hid_keyboard.keyboard_type_v2' "$CONF")" iso
  # macOS already makes Win ⌘ and Alt ⌥; swapping them put ⌘ on Alt
  eq "Win and Alt are not remapped" "$(jq -r '[.. | objects | select(has("from")) | .from.key_code // empty | select(test("command|option"))] | length' "$CONF")" 0
fi

check "--dry-run succeeds" run --dry-run
check "--dry-run changes nothing" test ! -L "$target"

check "applies" run
check "folder is linked to the repo" test "$(readlink "$target")" = "$REPO_ROOT/config/karabiner"
backup="$(find "$TMP/home/.config" -maxdepth 1 -name 'karabiner.backup.*' | head -1)"
check "the old config is backed up" grep -q '"old":true' "$backup/karabiner.json"
check "running again is harmless" run
check "Karabiner is reloaded" grep -q "^launchctl kickstart" "$TMP/home/calls"
eq "running again makes no second backup" "$(find "$TMP/home/.config" -maxdepth 1 -name 'karabiner.backup.*' | wc -l | tr -d ' ')" 1

rm -rf "$TMP/Karabiner-Elements.app" "$target"
check "fails without Karabiner installed" test "$(run '' >/dev/null 2>&1; echo $?)" -ne 0

echo ""
echo "  $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
