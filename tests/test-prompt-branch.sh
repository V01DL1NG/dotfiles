#!/usr/bin/env bash
# The plain prompt prints the git branch. A branch name may contain %, which zsh would
# read as a prompt escape (%B bold, %F colour, %{...%} raw text): it must show as typed.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }

command -v zsh >/dev/null 2>&1 || { echo "  - zsh is not installed: skipped"; exit 0; }
TMP="$(mktemp -d)" || exit 1; trap 'rm -rf "$TMP"' EXIT

# the engine file has @accent@ placeholders that the theme fills in
sed 's/@accent2\?@/red/g' "$REPO_ROOT/shell/engines/plain.zsh" > "$TMP/plain.zsh"

R="$TMP/r"; git init -q -b main "$R"
git -C "$R" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m c

shows() { # <branch name> -> what the prompt prints for it, with prompt escapes expanded
  git -C "$R" checkout -q -B "$1"
  ( cd "$R" && zsh -f -c 'source "$1"; print -rP -- "$(_git_branch)"' _ "$TMP/plain.zsh" 2>&1 ) | LC_ALL=C sed 's/\x1b\[[0-9;]*m//g'
}

got="$(shows 'fix/100%done')";    [ "$got" = " [fix/100%done]" ] && ok "a % in the branch shows as typed" || bad "a % was changed: '$got'"
got="$(shows 'x%Bbold%b')";       [ "$got" = " [x%Bbold%b]" ]   && ok "%B in a branch does not turn on bold"  || bad "%B was read as an escape: '$got'"
got="$(shows 'a%{b%}c')";         [ "$got" = " [a%{b%}c]" ]     && ok "%{ %} in a branch is not raw output"     || bad "%{ %} was read as an escape: '$got'"
got="$(shows 'plain-branch')";    [ "$got" = " [plain-branch]" ] && ok "an ordinary branch is unchanged"        || bad "an ordinary branch changed: '$got'"

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
