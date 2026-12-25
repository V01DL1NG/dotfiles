#!/usr/bin/env bash
# test-brew-path.sh — tests the Homebrew PATH block in every profile zshrc
# Uses stub brew binaries in a temp folder. Must run on bash 3.2.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

ZSH_BIN="$(command -v zsh || true)"
if [ -z "$ZSH_BIN" ]; then echo "zsh not found — skipping"; exit 0; fi

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
trap 'rm -rf "$TMP"' EXIT
ARM="$TMP/opt-homebrew"; INTEL="$TMP/usr-local"

# shellcheck source=scripts/lib/themes.sh
. "$REPO_ROOT/scripts/lib/themes.sh"
PROFILES="$(theme_style_list "$REPO_ROOT")"
for p in $PROFILES; do
  theme_assemble_zshrc "$REPO_ROOT" velvet "$p" "$TMP/rc-$p" || exit 1
done

stub_brew() {
  mkdir -p "$1/bin"
  # shellcheck disable=SC2016  # $PATH expands in the evaluating shell
  printf '#!/bin/sh\n[ "$1" = shellenv ] && echo "export PATH=\\"%s/bin:\\$PATH\\""\n' "$1" > "$1/bin/brew"
  chmod +x "$1/bin/brew"
}

block() {
  sed -n '/^# >>> homebrew$/,/^# <<< homebrew$/p' "$TMP/rc-$1" \
    | sed -e "s|/opt/homebrew|$ARM|g" -e "s|/usr/local|$INTEL|g"
}

# path_after <starting PATH> — runs the block, prints the resulting PATH
path_after() {
  # shellcheck disable=SC2016  # expands inside zsh
  PATH="$1" "$ZSH_BIN" -f -c 'source "$1" || exit 1; print -r -- "$PATH"' zsh "$TMP/block.zsh" 2>&1
}

line_of() { grep -n -m1 -- "$1" "$TMP/rc-$2" | cut -d: -f1; }

BASE=/usr/bin:/bin
first=""
for p in $PROFILES; do
  section "$p"
  block "$p" > "$TMP/block.zsh"
  if [ ! -s "$TMP/block.zsh" ]; then fail "$p has a homebrew block"; continue; fi
  pass "$p has a homebrew block"
  if [ -z "$first" ]; then first="$(cat "$TMP/block.zsh")"
  else eq "block matches the other profiles" "$(cat "$TMP/block.zsh")" "$first"; fi

  rm -rf "$ARM" "$INTEL"
  eq "no Homebrew: PATH unchanged, no output" "$(path_after "$BASE")" "$BASE"
  stub_brew "$INTEL"
  eq "uses the second location" "$(path_after "$BASE")" "$INTEL/bin:$BASE"
  stub_brew "$ARM"
  eq "prefers the first location" "$(path_after "$BASE")" "$ARM/bin:$BASE"
  eq "brew already on PATH: unchanged" "$(path_after "$BASE:$INTEL/bin")" "$BASE:$INTEL/bin"

  start="$(line_of '^# >>> homebrew$' "$p")"
  check "comes before compinit" test "$start" -lt "$(line_of '^autoload -Uz compinit' "$p")"
  prompt="$(line_of 'p10k-instant-prompt' "$p")"
  if [ -n "$prompt" ]; then check "comes after the instant prompt" test "$start" -gt "$prompt"; fi
done

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
