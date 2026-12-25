#!/usr/bin/env bash
# test-yazi-function.sh — tests the `y` wrapper in every profile zshrc
# Uses a stub yazi. Must run on bash 3.2.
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
mkdir -p "$TMP/bin" "$TMP/empty-bin" "$TMP/start" "$TMP/dest dir" "$TMP/tmpdir"

# shellcheck source=scripts/lib/themes.sh
. "$REPO_ROOT/scripts/lib/themes.sh"
PROFILES="$(theme_style_list "$REPO_ROOT")"
for p in $PROFILES; do
  theme_assemble_zshrc "$REPO_ROOT" velvet "$p" "$TMP/rc-$p" || exit 1
done

cat > "$TMP/bin/yazi" <<'STUB'
#!/bin/sh
: > "$STUB_ARGS"
for a in "$@"; do
  case "$a" in
    --cwd-file=*) printf '%s' "$STUB_CWD" > "${a#--cwd-file=}" ;;
    *) printf '%s\n' "$a" >> "$STUB_ARGS" ;;
  esac
done
STUB
chmod +x "$TMP/bin/yazi"

block() { sed -n '/^# >>> yazi$/,/^# <<< yazi$/p' "$TMP/rc-$1"; }

# run_y <cwd the stub reports> [args...] — prints the shell's directory afterwards
run_y() {
  local cwd="$1"; shift
  # shellcheck disable=SC2016  # expands inside zsh
  STUB_CWD="$cwd" STUB_ARGS="$TMP/args" TMPDIR="$TMP/tmpdir" \
    PATH="$TMP/bin:/usr/bin:/bin" "$ZSH_BIN" -f -c \
    'source "$1"; shift; cd "$1"; shift; y "$@"; print -r -- "$PWD"' \
    zsh "$TMP/block.zsh" "$TMP/start" "$@"
}

first=""
for p in $PROFILES; do
  section "$p"
  block "$p" > "$TMP/block.zsh"
  if [ ! -s "$TMP/block.zsh" ]; then fail "$p has a yazi block"; continue; fi
  pass "$p has a yazi block"
  if [ -z "$first" ]; then first="$(cat "$TMP/block.zsh")"
  else eq "block matches the other profiles" "$(cat "$TMP/block.zsh")" "$first"; fi
  eq "follows yazi to its last directory" "$(run_y "$TMP/dest dir")" "$TMP/dest dir"
  eq "stays put on an empty cwd file" "$(run_y "")" "$TMP/start"
  eq "stays put when the directory is gone" "$(run_y "$TMP/missing" 2>&1)" "$TMP/start"
  run_y "" --chooser-file "two words" >/dev/null
  eq "passes arguments through" "$(cat "$TMP/args")" "$(printf '%s\n' --chooser-file "two words")"
  eq "removes its temp file" "$(ls -A "$TMP/tmpdir")" ""
  # shellcheck disable=SC2016  # expands inside zsh
  check "y is not defined without yazi" env PATH="$TMP/empty-bin" "$ZSH_BIN" -f -c \
    'source "$1"; (( ! $+functions[y] ))' zsh "$TMP/block.zsh"
done

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
