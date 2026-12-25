#!/usr/bin/env bash
# Tests for .githooks/: a commit that would leak, or name a second author, is refused.
# The repository is a throwaway one in a temporary folder with this repository's hooks.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { # <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi
}
. "$REPO_ROOT/scripts/lib/public-safe.sh"
GOOD_EMAIL="1234567+$PS_AUTHOR_NAME@users.noreply.github.com"

R="$TMP/r"; mkdir -p "$R/scripts/lib" "$TMP/home"
cp -R "$REPO_ROOT/.githooks" "$R/.githooks"
cp "$REPO_ROOT/scripts/lib/public-safe.sh" "$R/scripts/lib/"
git -C "$R" init -q -b main
git -C "$R" config core.hooksPath .githooks
git -C "$R" config user.name "$PS_AUTHOR_NAME"
git -C "$R" config user.email "$GOOD_EMAIL"
export HOME="$TMP/home"   # no denylist of the real user is read

try() { # <message> -> exit status of git commit with the staged changes
  git -C "$R" commit -q -m "$1" >/dev/null 2>&1; echo $?
}

echo "── allowed"
echo "hello" > "$R/notes.txt"; git -C "$R" add notes.txt
eq "a clean commit by the author goes through" "$(try 'add notes')" 0

echo "── refused"
echo "x" > "$R/.env"; git -C "$R" add -f .env
eq "a file that must stay local" "$(try 'add env')" 1
git -C "$R" rm -q --cached .env

echo "more" >> "$R/notes.txt"; git -C "$R" add notes.txt
eq "a Co-Authored-By line" "$(try $'add\n\nCo-Authored-By: Someone <x@example.com>')" 1

git -C "$R" config user.email "someone@example.com"
eq "an author address that is not the noreply one" "$(try 'as someone else')" 1
git -C "$R" config user.email "$GOOD_EMAIL"
git -C "$R" config user.name "Someone Else"
eq "an author name that is not yours" "$(try 'as someone else')" 1
git -C "$R" config user.name "$PS_AUTHOR_NAME"

mkdir -p "$TMP/home/.config/dotfiles"; echo "janedoe" > "$TMP/home/.config/dotfiles/public-denylist"
echo "by janedoe" >> "$R/notes.txt"; git -C "$R" add notes.txt
eq "a word from the denylist" "$(try 'add a name')" 1
rm "$TMP/home/.config/dotfiles/public-denylist"

if command -v gitleaks >/dev/null 2>&1; then
  git -C "$R" checkout -q -- notes.txt
  # a made-up key in the shape gitleaks knows, put together here so that this file
  # does not hold a whole one (gitleaks would flag the repository itself)
  id_a="AKIA"; id_b="IOSFODNN7EXAMPLG"; sec_a="wJalrXUtnFEMI/K7MDENG"; sec_b="/bPxRfiCYEXAMPLEKEY"
  printf 'aws_access_key_id = "%s%s"\naws_secret_access_key = "%s%s"\n' "$id_a" "$id_b" "$sec_a" "$sec_b" > "$R/conf.txt"
  git -C "$R" add conf.txt
  eq "a secret" "$(try 'add keys')" 1
else
  echo "  - gitleaks is not installed: the secret check is skipped"
fi

echo "── pre-push (called the way git calls it: remote, address, then one line per ref on stdin)"
git -C "$R" checkout -q -- . 2>/dev/null; git -C "$R" reset -q --hard 2>/dev/null
git -C "$R" config user.name "$PS_AUTHOR_NAME"; git -C "$R" config user.email "$GOOD_EMAIL"
echo one > "$R/f.txt"; git -C "$R" add f.txt; git -C "$R" commit -q -m c1; C1="$(git -C "$R" rev-parse HEAD)"
echo two > "$R/f.txt"; git -C "$R" add f.txt; git -C "$R" commit -q -m c2; C2="$(git -C "$R" rev-parse HEAD)"
ZERO="0000000000000000000000000000000000000000"
GOOD_URL="https://github.com/V01DL1NG/dotfiles.git"
push() { # <url> <local ref> <local sha> <remote ref> <remote sha> -> exit status of the hook
  ( cd "$R" && printf '%s %s %s %s\n' "$2" "$3" "$4" "$5" | bash .githooks/pre-push origin "$1" >/dev/null 2>&1 ); echo $?
}
eq "a new branch to this repository" "$(push "$GOOD_URL" refs/heads/x "$C2" refs/heads/x $ZERO)" 0
eq "the first push of main, to an empty repository" "$(push "$GOOD_URL" refs/heads/main "$C2" refs/heads/main $ZERO)" 0
eq "a fast-forward of a branch" "$(push "$GOOD_URL" refs/heads/x "$C2" refs/heads/x "$C1")" 0
eq "deleting a branch" "$(push "$GOOD_URL" "(delete)" $ZERO refs/heads/x "$C1")" 0
eq "ssh address of this repository" "$(push git@github.com:V01DL1NG/dotfiles.git refs/heads/x "$C2" refs/heads/x $ZERO)" 0
eq "another repository" "$(push https://github.com/someone/else.git refs/heads/x "$C2" refs/heads/x $ZERO)" 1
eq "this repository's name under another owner" "$(push https://github.com/someone/dotfiles.git refs/heads/x "$C2" refs/heads/x $ZERO)" 1
eq "a force-push" "$(push "$GOOD_URL" refs/heads/x "$C1" refs/heads/x "$C2")" 1
eq "a direct push to main, once it exists" "$(push "$GOOD_URL" refs/heads/main "$C2" refs/heads/main "$C1")" 1
eq "deleting main" "$(push "$GOOD_URL" "(delete)" $ZERO refs/heads/main "$C1")" 1

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
