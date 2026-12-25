#!/usr/bin/env bash
# test-font-config.sh — test suite for font-config.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

# ── Syntax ────────────────────────────────────────────────────────────────────
section "Syntax"

if bash -n "$REPO_ROOT/setup/font-config.sh" 2>/dev/null; then
  pass "bash -n font-config.sh"
else
  fail "bash -n font-config.sh — syntax error"
fi

# ── only the Nerd Font counts ────────────────────────────────────────────────
FAKE="$(mktemp -d)"; mkdir -p "$FAKE/Library/Fonts"
: > "$FAKE/Library/Fonts/FiraCode-Regular.ttf"
present() { HOME="$FAKE" /bin/bash -c 'FONT_CONFIG_SOURCE_ONLY=1 . "$0/setup/font-config.sh"; DOTFILES_OS=macos; _font_file_present' "$REPO_ROOT"; }
if [ -z "$(ls /Library/Fonts/FiraCodeNerdFont*.ttf 2>/dev/null)" ]; then
  if present; then fail "plain Fira Code counted as the Nerd Font"; else pass "plain Fira Code is not the Nerd Font"; fi
fi
: > "$FAKE/Library/Fonts/FiraCodeNerdFontMono-Regular.ttf"
if present; then pass "the Nerd Font is found"; else fail "Nerd Font not found"; fi
rm -rf "$FAKE"

# ── files in place but not registered ────────────────────────────────────────
reg() { # <yes|no> <answer> ; brew is a stand-in
  printf '%s\n' "$2" | FONT_REGISTERED="$1" /bin/bash -c '
    FONT_CONFIG_SOURCE_ONLY=1 . "$0/setup/font-config.sh"; DOTFILES_OS=macos; DRY_RUN=false
    brew() { echo "BREW $*"; }; FONT_SYSTEM_DIR="$(mktemp -d)"
    _font_registered && echo registered || _register_font' "$REPO_ROOT" 2>&1
}
if reg yes "" | grep -q '^registered'; then pass "a registered font needs nothing"; else fail "registered font"; fi
if reg no "" | grep -q 'BREW'; then fail "installed for all users without a yes"; else pass "Enter alone installs nothing"; fi
if reg no y | grep -q 'BREW reinstall --cask font-fira-code-nerd-font --fontdir='; then
  pass "yes installs it into the system folder"; else fail "no system-wide install after yes"; fi

# ── detect_terminal_font_status — Ghostty + Kitty ────────────────────────────
section "detect_terminal_font_status — Ghostty + Kitty"

FONT_CONFIG_SOURCE_ONLY=1 . "$REPO_ROOT/setup/font-config.sh"

TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST"' EXIT

# Ghostty: override points to absent file → installed_not_configured
status="$(detect_terminal_font_status ghostty "$TMPDIR_TEST/no-such-file")"
if [ "$status" = "installed_not_configured" ]; then pass "ghostty: absent config → installed_not_configured"; else fail "ghostty: absent config → got '$status'"; fi

# Ghostty: config without font line → installed_not_configured
printf 'theme = dark\n' > "$TMPDIR_TEST/ghostty-no-font.conf"
status="$(detect_terminal_font_status ghostty "$TMPDIR_TEST/ghostty-no-font.conf")"
if [ "$status" = "installed_not_configured" ]; then pass "ghostty: no font line → installed_not_configured"; else fail "ghostty: no font line → got '$status'"; fi

# Ghostty: config with correct font line → installed_configured
printf 'font-family = FiraCode Nerd Font\nfont-size = 13\n' > "$TMPDIR_TEST/ghostty-ok.conf"
status="$(detect_terminal_font_status ghostty "$TMPDIR_TEST/ghostty-ok.conf")"
if [ "$status" = "installed_configured" ]; then pass "ghostty: correct font → installed_configured"; else fail "ghostty: correct font → got '$status'"; fi

# Kitty: config with correct font line → installed_configured
printf 'font_family      FiraCode Nerd Font\nfont_size 13.0\n' > "$TMPDIR_TEST/kitty-ok.conf"
status="$(detect_terminal_font_status kitty "$TMPDIR_TEST/kitty-ok.conf")"
if [ "$status" = "installed_configured" ]; then pass "kitty: correct font → installed_configured"; else fail "kitty: correct font → got '$status'"; fi

# Kitty: config without font line → installed_not_configured
printf 'font_size 13.0\n' > "$TMPDIR_TEST/kitty-no-font.conf"
status="$(detect_terminal_font_status kitty "$TMPDIR_TEST/kitty-no-font.conf")"
if [ "$status" = "installed_not_configured" ]; then pass "kitty: no font line → installed_not_configured"; else fail "kitty: no font line → got '$status'"; fi

# ── detect_terminal_font_status — VS Code ────────────────────────────────────
section "detect_terminal_font_status — VS Code"

# VS Code: override points to absent file → installed_not_configured
status="$(detect_terminal_font_status vscode "$TMPDIR_TEST/no-settings.json")"
if [ "$status" = "installed_not_configured" ]; then pass "vscode: absent settings.json → installed_not_configured"; else fail "vscode: absent settings.json → got '$status'"; fi

# VS Code: settings.json without font key → installed_not_configured
printf '{\n    "editor.fontSize": 14\n}\n' > "$TMPDIR_TEST/vscode-no-font.json"
status="$(detect_terminal_font_status vscode "$TMPDIR_TEST/vscode-no-font.json")"
if [ "$status" = "installed_not_configured" ]; then pass "vscode: settings without font key → installed_not_configured"; else fail "vscode: settings without font key → got '$status'"; fi

# VS Code: settings.json with font key set to FiraCode → installed_configured
printf '{\n    "terminal.integrated.fontFamily": "FiraCode Nerd Font"\n}\n' \
  > "$TMPDIR_TEST/vscode-ok.json"
status="$(detect_terminal_font_status vscode "$TMPDIR_TEST/vscode-ok.json")"
if [ "$status" = "installed_configured" ]; then pass "vscode: fontFamily = FiraCode → installed_configured"; else fail "vscode: fontFamily = FiraCode → got '$status'"; fi

# ── detect_terminal_font_status — iTerm2 (macOS only) ────────────────────────
section "detect_terminal_font_status — iTerm2"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "  ! iTerm2 tests skipped (macOS only)"
else
  FONT_CONFIG_SOURCE_ONLY=1 . "$REPO_ROOT/setup/font-config.sh"

  ITERM_MOCK_DIR="$TMPDIR_TEST/DynamicProfiles"
  mkdir -p "$ITERM_MOCK_DIR"

  # iTerm2: profile with "Normal Font" containing FiraCode → installed_configured
  printf '{"Profiles": [{"Normal Font": "FiraCodeNFM-Reg 13", "Name": "Velvet"}]}\n' \
    > "$ITERM_MOCK_DIR/velvet.json"
  status="$(detect_terminal_font_status iterm2 "$ITERM_MOCK_DIR")"
  if [ "$status" = "installed_configured" ]; then pass "iterm2: profile with FiraCode Normal Font → installed_configured"; else fail "iterm2: profile with FiraCode Normal Font → got '$status'"; fi

  # iTerm2: profile without "Normal Font" key → installed_not_configured
  rm "$ITERM_MOCK_DIR/velvet.json"
  printf '{"Profiles": [{"Name": "Plain"}]}\n' \
    > "$ITERM_MOCK_DIR/plain.json"
  status="$(detect_terminal_font_status iterm2 "$ITERM_MOCK_DIR")"
  if [ "$status" = "installed_not_configured" ]; then pass "iterm2: profile without FiraCode → installed_not_configured"; else fail "iterm2: profile without FiraCode → got '$status'"; fi

  # iTerm2: empty DynamicProfiles dir → installed_not_configured
  rm -f "$ITERM_MOCK_DIR"/*.json
  status="$(detect_terminal_font_status iterm2 "$ITERM_MOCK_DIR")"
  if [ "$status" = "installed_not_configured" ]; then pass "iterm2: empty DynamicProfiles → installed_not_configured"; else fail "iterm2: empty DynamicProfiles → got '$status'"; fi
fi

# ── Arg parsing ───────────────────────────────────────────────────────────────
section "Arg parsing"

# --status exits 0
if bash "$REPO_ROOT/setup/font-config.sh" --status </dev/null >/dev/null 2>&1; then pass "--status exits 0"; else fail "--status exits non-zero"; fi

# --dry-run exits 0
if bash "$REPO_ROOT/setup/font-config.sh" --dry-run </dev/null >/dev/null 2>&1; then pass "--dry-run exits 0"; else fail "--dry-run exits non-zero"; fi

# unknown flag exits non-zero
if bash "$REPO_ROOT/setup/font-config.sh" --badflag </dev/null >/dev/null 2>&1; then fail "--badflag should exit non-zero"; else pass "--badflag exits non-zero"; fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
