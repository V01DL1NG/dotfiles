#!/usr/bin/env bash
# Tests for scripts/lib/mmm.sh. The releases come from a local repository and
# installing is a stand-in: nothing is downloaded or installed.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" MMM_REPO="$TMP/repo"; mkdir -p "$HOME"
PASS=0; FAIL=0
eq() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS+1)); else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL+1)); fi; }
g() { git -C "$MMM_REPO" -c user.name=t -c user.email=t@example.com "$@"; }
git init -q "$MMM_REPO"; g commit -q --allow-empty -m one
. "$ROOT/scripts/lib/mmm.sh"
mmm_install() { echo "$*" >> "$TMP/installs"; [ -z "${BREAK:-}" ]; }
installs() { cat "$TMP/installs" 2>/dev/null; : > "$TMP/installs"; }

mmm_sync >/dev/null; eq "not added: nothing is done" "$(installs)" ""
mmm_add "$ROOT" player >/dev/null 2>&1; eq "no release: adding fails" "$?" 1
g tag v0.2.0; g tag v0.10.0; g tag not-a-release
mmm_add "$ROOT" player >/dev/null; eq "the newest release, by number" "$(installs)" v0.10.0
eq "the config is linked" "$(readlink "$HOME/.config/mmm/config.toml")" "$ROOT/config/player.toml"
mmm_sync >/dev/null; eq "current: nothing is installed" "$(installs)" ""
g tag v1.0.0
mmm_sync check >/dev/null; eq "check installs nothing" "$(installs)" ""
BREAK=1 mmm_sync >/dev/null; eq "a failed update is reported" "$?" 1
eq "and the old version stays recorded" "$(mmm_state installed)" v0.10.0
installs >/dev/null
mmm_sync >/dev/null; eq "a new release is installed" "$(installs)" v1.0.0
mmm_add "$ROOT" player@v0.2.0 >/dev/null; installs >/dev/null
mmm_sync >/dev/null; eq "a pinned release stays" "$(installs)/$(mmm_state installed)" /v0.2.0
mkdir -p "$TMP/copy"; : > "$TMP/copy/pyproject.toml"
mmm_add "$ROOT" player --from "$TMP/copy" >/dev/null; installs >/dev/null
mmm_sync >/dev/null; eq "a local copy is not replaced" "$(installs)" ""
mmm_add "$ROOT" 'player@$(id)' >/dev/null 2>&1; eq "an odd name is refused" "$?" 1
rm "$HOME/.config/mmm/config.toml"; echo mine > "$HOME/.config/mmm/config.toml"
mmm_link_config "$ROOT" >/dev/null; eq "your own config is kept" "$(cat "$HOME/.config/mmm/config.toml")" mine
Z="$HOME/.zshenv"
eq "PATH is set up in one block" "$(grep -c '>>> dotfiles' "$Z")" 1
mmm_sync >/dev/null; mmm_path >/dev/null
eq "and only once" "$(grep -c '>>> dotfiles' "$Z")" 1
if command -v zsh >/dev/null; then
  eq "a new shell finds the folder" \
    "$(env -i HOME="$HOME" PATH=/usr/bin:/bin "$(command -v zsh)" -c 'print -r -- ${PATH%%:*}')" "$HOME/.local/bin"
fi
printf 'export MINE=1\n' > "$Z"; mmm_path >/dev/null
eq "what you had stays" "$(head -n 1 "$Z")" "export MINE=1"
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
