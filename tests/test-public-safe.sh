#!/usr/bin/env bash
# test-public-safe.sh — this repository is public: no secrets, no personal data, one author.
#
# Checks the tracked files and every commit against scripts/lib/public-safe.sh. gitleaks
# also runs when it is installed (it must be, in CI). Words only you know go in a file
# outside the repository, one per line: ~/.config/dotfiles/public-denylist
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1
# shellcheck source=../scripts/lib/public-safe.sh
. "$REPO_ROOT/scripts/lib/public-safe.sh"

PASS=0; FAIL=0
ok()   { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad()  { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
none() { # <name> <hits>: passes when there are no hits
  if [ -z "$2" ]; then ok "$1"; else bad "$1"; printf '%s\n' "$2" | head -5 | sed 's/^/      /'; fi
}

# These two files hold the patterns themselves
SELF=(':!tests/test-public-safe.sh' ':!scripts/lib/public-safe.sh')

echo "── commits"
# merge commits are left out: CI tests a merge of the pull request into the branch
authors="$(git log --all --no-merges --format='%an|%ae' | sort -u)"
wrong=""
while IFS='|' read -r name email; do
  [ -n "$name$email" ] || continue
  if [ "$name" != "$PS_AUTHOR_NAME" ] || ! grep -Eq "$PS_NOREPLY_RE" <<<"$email"; then
    wrong="$wrong$name <$email>"$'\n'
  fi
done <<<"$authors"
none "every commit is by $PS_AUTHOR_NAME, with the GitHub noreply address" "${wrong%$'\n'}"
none "no commit names a co-author" "$(git log --all --no-merges --format='%H %B' | grep -i -E '^([0-9a-f]{40} )?co-authored-by:' | head -3)"
none "no commit message holds an address that is not a placeholder" \
  "$(git log --all --no-merges --format='%B' | grep -o -E "$PS_EMAIL_RE" | grep -v -E "$PS_EMAIL_OK_RE" | sort -u)"

echo "── files"
none "no key, token, login or machine-only file is tracked" "$(git ls-files | ps_bad_paths)"
none "no private key or public key material" "$(git grep -n -I -E -e "$PS_PRIVATE_KEY_RE" -- . "${SELF[@]}")"
none "no token, password or secret is assigned a value" "$(git grep -n -I -i -E -e "$PS_SECRET_ASSIGN_RE" -- . "${SELF[@]}")"

emails="$(git grep -I -h -o -E -e "$PS_EMAIL_RE" -- . "${SELF[@]}" | grep -v -E "$PS_EMAIL_OK_RE" | sort -u)"
none "every address is a placeholder or GitHub's own" "$emails"

homes="$(git grep -I -h -o -E -e "$PS_HOME_RE" -- . "${SELF[@]}" | sort -u | grep -v -E "$PS_HOME_OK_RE")"
none "home folders are made-up names, not yours" "$homes"

ips="$(git grep -I -h -o -E -e "$PS_IP_RE" -- . "${SELF[@]}" | sort -u | grep -v -E "$PS_IP_OK_RE")"
none "the only addresses of machines are loopback and the documentation example" "$ips"

echo "── your own words"
if [ -s "$PS_DENYLIST" ]; then
  hits=""
  while IFS= read -r word; do
    case "$word" in ''|'#'*) continue ;; esac
    found="$(git grep -n -I -i -F -e "$word" -- . | head -2)$(git log --all --format='%an %ae %cn %ce %B' | grep -i -F -e "$word" | head -2)"
    [ -z "$found" ] || hits="$hits'$word' is in the repository"$'\n'
  done < "$PS_DENYLIST"
  none "none of the words in $PS_DENYLIST appears in a file or a commit" "${hits%$'\n'}"
else
  echo "  - no denylist at $PS_DENYLIST (optional, skipped)"
fi

echo "── gitleaks"
if command -v gitleaks >/dev/null 2>&1; then
  if gitleaks detect --source . --no-banner --redact >/dev/null 2>&1; then ok "no secret in any commit"
  else bad "gitleaks found a secret in the history (run: gitleaks detect --source . --redact -v)"; fi
  if gitleaks detect --source . --no-git --no-banner --redact >/dev/null 2>&1; then ok "no secret in the files"
  else bad "gitleaks found a secret in the files (run: gitleaks detect --source . --no-git --redact -v)"; fi
elif [ -n "${CI:-}" ]; then
  bad "gitleaks is not installed, and CI must run it"
else
  echo "  - gitleaks is not installed (brew install gitleaks): skipped"
fi

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
