#!/usr/bin/env bash
# test-clipboard.sh — tests `copy` in every profile's zshrc
# Uses stub clipboard tools, so the real clipboard is never touched.
# Must run on bash 3.2.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

ZSH_BIN="$(command -v zsh || true)"
if [ -z "$ZSH_BIN" ]; then echo "zsh not found — skipping"; exit 0; fi

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=scripts/lib/themes.sh
. "$REPO_ROOT/scripts/lib/themes.sh"
PROFILES="$(theme_style_list "$REPO_ROOT")"
for p in $PROFILES; do
  theme_assemble_zshrc "$REPO_ROOT" velvet "$p" "$TMP/rc-$p" || exit 1
done

# stubs <dir> <tool>… — each stub reports its name, arguments and stdin
stubs() {
  local dir="$TMP/$1" t; shift
  mkdir -p "$dir"
  for t in "$@"; do
    printf '#!/bin/sh\nprintf "%%s|%%s|" "%s" "$*"; /bin/cat\n' "$t" > "$dir/$t"
    chmod +x "$dir/$t"
  done
}
stubs all pbcopy xclip xsel
stubs xsel-only xsel
stubs none

# run_copy <stub dir> <OSTYPE> <DISPLAY> <WAYLAND_DISPLAY> [preset]
run_copy() {
  # shellcheck disable=SC2016  # expands inside zsh
  env -i DISPLAY="$3" WAYLAND_DISPLAY="$4" DOTFILES_CLIPBOARD="${5:-}" \
    "$ZSH_BIN" -f -c '
      path=("$2"); OSTYPE="$3"
      source "$1"
      if (( $+functions[copy] )); then print -rn -- hello | copy; else print -r -- undefined; fi
    ' zsh "$TMP/block.zsh" "$TMP/$1" "$2" 2>&1
}

first=""
for p in $PROFILES; do
  section "$p"
  sed -n '/^# >>> clipboard$/,/^# <<< clipboard$/p' "$TMP/rc-$p" > "$TMP/block.zsh"
  if [ ! -s "$TMP/block.zsh" ]; then fail "$p has a clipboard block"; continue; fi
  pass "$p has a clipboard block"
  if [ -z "$first" ]; then first="$(cat "$TMP/block.zsh")"
  else eq "block matches the other profiles" "$(cat "$TMP/block.zsh")" "$first"; fi
  eq "macOS uses pbcopy"                "$(run_copy all darwin27.0 "" "")"        "pbcopy||hello"
  eq "Linux X11 prefers xclip"          "$(run_copy all linux-gnu :0 "")"         "xclip|-sel clip|hello"
  eq "Linux Wayland session works too"  "$(run_copy all linux-gnu "" wayland-0)"  "xclip|-sel clip|hello"
  eq "Linux falls back to xsel"         "$(run_copy xsel-only linux-gnu :0 "")"   "xsel|--clipboard|hello"
  eq "Linux server has no copy"         "$(run_copy all linux-gnu "" "")"         "undefined"
  eq "Linux without a tool has no copy" "$(run_copy none linux-gnu :0 "")"        "undefined"
  eq "a preset DOTFILES_CLIPBOARD wins" "$(run_copy all darwin27.0 "" "" "xsel -b")" "xsel|-b|hello"
done

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
