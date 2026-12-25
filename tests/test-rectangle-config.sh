#!/usr/bin/env bash
# test-rectangle-config.sh — setup/rectangle-config.sh with stand-ins for
# defaults, osascript, open and pgrep: the real settings are never touched.
set -uo pipefail
REPO_ROOT="$(dirname "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")"
PASS=0; FAIL=0
pass()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()  { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
check() { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()    { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "${TMP:?}"' EXIT
mkdir -p "$TMP/bin" "$TMP/home" "$TMP/Rectangle.app"
cat > "$TMP/bin/defaults" <<'STUB'
#!/bin/sh
echo "defaults $*" >> "$HOME/calls"
if [ "$1" = export ]; then [ -z "${EXPORT_FAILS:-}" ] || exit 1; echo old-settings > "$3"; fi
STUB
for stub in osascript open; do printf '#!/bin/sh\necho "%s $*" >> "$HOME/calls"\n' "$stub" > "$TMP/bin/$stub"; done
printf '#!/bin/sh\nexit 1\n' > "$TMP/bin/pgrep"
chmod +x "$TMP/bin/"*
run() { env HOME="$TMP/home" PATH="$TMP/bin:$PATH" _DOTFILES_FORCE_OS=macos DOTFILES_RECTANGLE_APP="$TMP/Rectangle.app" bash "$REPO_ROOT/setup/rectangle-config.sh" "$@"; }
calls() { cat "$TMP/home/calls" 2>/dev/null; }

# every action once, and no two on the same keys
keys="$(grep -vE '^(#|$)' "$REPO_ROOT/config/rectangle.conf")"
eq "no key combination is used twice" "$(awk '$2 != "none" {print $2, $3}' <<<"$keys" | sort | uniq -d)" ""
eq "no action is listed twice" "$(awk '{print $1}' <<<"$keys" | sort | uniq -d)" ""

check "--dry-run succeeds" run --dry-run
eq "--dry-run changes nothing" "$(calls)" ""

check "applies" run
check "left half is Control+Option+H" grep -qx 'defaults write com.knollsoft.Rectangle leftHalf -dict keyCode -int 4 modifierFlags -int 786432' "$TMP/home/calls"
check "next screen adds Command" grep -qx 'defaults write com.knollsoft.Rectangle nextDisplay -dict keyCode -int 37 modifierFlags -int 1835008' "$TMP/home/calls"
check "the clashing todo shortcut is cleared" grep -qx 'defaults write com.knollsoft.Rectangle reflowTodo -dict' "$TMP/home/calls"
check "the old settings are backed up" grep -qx old-settings "$(find "$TMP/home/.dotfiles-backups/rectangle" -type f | head -1)"
check "the backup comes before the first write" test "$(grep -n '^defaults export' "$TMP/home/calls" | cut -d: -f1)" -lt "$(grep -n '^defaults write' "$TMP/home/calls" | head -1 | cut -d: -f1)"
check "Rectangle is started again" grep -q '^open ' "$TMP/home/calls"

: > "$TMP/home/calls"
EXPORT_FAILS=1 run >/dev/null 2>&1; status=$?
check "a failed backup stops it" test "$status" -ne 0
eq "and nothing is written" "$(grep -c '^defaults write' "$TMP/home/calls")" "0"

: > "$TMP/home/calls"
echo 'leftHalf ctrl+opt nosuchkey' > "$TMP/bad.conf"
DOTFILES_RECTANGLE_CONF="$TMP/bad.conf" run >/dev/null 2>&1; status=$?
check "an unknown key is refused" test "$status" -ne 0
eq "before anything happens" "$(calls)" ""

echo ""; echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
