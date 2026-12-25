#!/usr/bin/env bash
# test-dock-config.sh — tests for dock-config.sh
# macOS-only; exits 0 on Linux with a skip message.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Skipping dock-config tests (macOS only)"
  exit 0
fi

# ── Syntax check ──────────────────────────────────────────────────────────────
section "Syntax"

if bash -n "$REPO_ROOT/setup/dock-config.sh" 2>/dev/null; then
  pass "bash -n dock-config.sh"
else
  fail "bash -n dock-config.sh — syntax error"
fi

# ── dry-run output ────────────────────────────────────────────────────────────
section "dry-run output"

# Build a fixture config dir with a known config
FIXTURE_DIR="$(mktemp -d)"
trap 'rm -rf "$FIXTURE_DIR"' EXIT
cat > "$FIXTURE_DIR/work.txt" <<'EOF'
# dock-position: left
# dock-clear: yes
/Applications/Finder.app
---
/Applications/Arc.app
EOF

dry_out() {
  DOCK_CONFIG_DIR="$FIXTURE_DIR" \
    bash "$REPO_ROOT/setup/dock-config.sh" --apply work --dry-run 2>&1 || true
}
out="$(dry_out)"

# dockutil --remove all must appear
if echo "$out" | grep -q "dockutil --remove all"; then
  pass "dry-run: dockutil --remove all appears"
else
  fail "dry-run: dockutil --remove all missing"
fi

# /Applications/Finder.app must appear
if echo "$out" | grep -q "/Applications/Finder.app"; then
  pass "dry-run: /Applications/Finder.app appears"
else
  fail "dry-run: /Applications/Finder.app missing from output"
fi

# spacer command must appear (from --- line in fixture)
if echo "$out" | grep -q "type spacer"; then
  pass "dry-run: spacer command (--type spacer) appears"
else
  fail "dry-run: spacer command missing"
fi

# killall Dock must appear
if echo "$out" | grep -q "killall Dock"; then
  pass "dry-run: killall Dock appears"
else
  fail "dry-run: killall Dock missing"
fi


# ── Arg parsing ───────────────────────────────────────────────────────────────
section "Arg parsing"

# --apply with missing config exits 0 (skip, not error)
EMPTY_DIR="$(mktemp -d)"
if DOCK_CONFIG_DIR="$EMPTY_DIR" bash "$REPO_ROOT/setup/dock-config.sh" --apply work >/dev/null 2>&1; then
  pass "--apply work with missing config exits 0"
else
  fail "--apply work with missing config should exit 0"
fi
rm -rf "$EMPTY_DIR"

# Invalid args exit non-zero
if ! bash "$REPO_ROOT/setup/dock-config.sh" --invalid-flag >/dev/null 2>&1; then
  pass "invalid flag exits non-zero"
else
  fail "invalid flag should exit non-zero"
fi

# --dry-run exits 0 (interactive MODE, non-interactive stdin path)
if bash "$REPO_ROOT/setup/dock-config.sh" --dry-run </dev/null >/dev/null 2>&1; then
  pass "--dry-run exits 0"
else
  fail "--dry-run should exit 0"
fi

# The picker under macOS's own bash 3.2, with a stand-in list of apps and no fzf
picked="$(printf '1 2\n' | env DOCK_CONFIG_SOURCE_ONLY=1 PATH=/usr/bin:/bin /bin/bash -c '
  . "$0/setup/dock-config.sh"
  scan_apps() { printf "%s\n" "/Applications/One App.app" "/Applications/Two.app"; }
  fzf_app_picker work >/dev/null
  printf "%s|" "${SELECTED_APPS[@]}"' "$REPO_ROOT" 2>&1)" || true
if [ "$picked" = "/Applications/One App.app|/Applications/Two.app|" ]; then
  pass "the app picker works with bash 3.2"
else
  fail "app picker with bash 3.2: $picked"
fi

# Hiding the Dock: written only when the config says so
HIDE_DIR="$(mktemp -d)"
hide_calls() { # <header line>
  printf '# dock-position: bottom\n%s\n/Applications/Safari.app\n' "$1" > "$HIDE_DIR/work.txt"
  DOCK_CONFIG_DIR="$HIDE_DIR" bash "$REPO_ROOT/setup/dock-config.sh" --apply work --dry-run 2>&1 \
    | grep -o 'com.apple.dock autohide -bool [a-z]*' || true
}
if [ "$(hide_calls '# dock-autohide: yes')" = "com.apple.dock autohide -bool true" ] \
   && [ "$(hide_calls '# dock-autohide: no')" = "com.apple.dock autohide -bool false" ] \
   && [ -z "$(hide_calls '# no setting')" ]; then
  pass "autohide follows the config, and is left alone without it"
else
  fail "autohide handling"
fi
saved="$(env DOCK_CONFIG_SOURCE_ONLY=1 /bin/bash -c '
  . "$0/setup/dock-config.sh"; DRY_RUN=true; SELECTED_APPS=(/Applications/Safari.app)
  dock_variant_stage >/dev/null 2>&1 <<< $'"'"'1\n2\n1'"'"'; save_dock_config work' "$REPO_ROOT" 2>&1)" || true
if grep -q '# dock-autohide: yes' <<<"$saved"; then pass "the choice is saved"; else fail "choice not saved: $saved"; fi
rm -rf "$HIDE_DIR"

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
echo ""

[ "$FAIL" -eq 0 ]
