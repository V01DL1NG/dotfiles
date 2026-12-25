#!/usr/bin/env bash
# test-workflows.sh — GitHub Actions in a public repository run code from pull requests, so
# the workflows keep to a few safe rules. Static checks of .github/: no network, no gh.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1
PASS=0; FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
none() { # <name> <hits>: passes when there are no hits
  if [ -z "$2" ]; then ok "$1"; else bad "$1"; printf '%s\n' "$2" | head -5 | sed 's/^/      /'; fi
}

FILES="$(ls .github/workflows/*.yml .github/workflows/*.yaml 2>/dev/null)"
[ -n "$FILES" ] || { echo "  no workflows"; exit 0; }
# comments do not count: look at the code of each line only
code() { sed 's/[[:space:]]#.*$//; /^[[:space:]]*#/d' "$@"; }

echo "── actions"
unpinned=""
for f in $FILES; do
  while IFS= read -r line; do
    ref="$(sed -E 's/.*uses:[[:space:]]*//; s/[[:space:]].*$//' <<<"$line")"
    case "$ref" in ./*|docker://*) continue ;; esac
    grep -Eq '@[0-9a-f]{40}$' <<<"$ref" || unpinned="$unpinned$f: $ref"$'\n'
  done < <(code "$f" | grep -E '^[[:space:]-]*uses:')
done
none "every action is pinned to a full commit, not a tag or branch" "${unpinned%$'\n'}"

nocreds=""
for f in $FILES; do
  n_checkout="$(code "$f" | grep -c -E 'uses:[[:space:]]*actions/checkout@')"
  n_safe="$(code "$f" | grep -c -E 'persist-credentials:[[:space:]]*false')"
  [ "$n_checkout" -le "$n_safe" ] || nocreds="$nocreds$f: a checkout keeps its token"$'\n'
done
none "a checkout does not keep the token (persist-credentials: false)" "${nocreds%$'\n'}"

echo "── permissions"
noperm=""
for f in $FILES; do code "$f" | grep -q -E '^permissions:' || noperm="$noperm$f"$'\n'; done
none "each workflow sets its permissions at the top" "${noperm%$'\n'}"
none "nothing asks for write access" "$(code $FILES | grep -n -E '(:|^)[[:space:]]*[a-z-]+:[[:space:]]*write\b|write-all' | head -3)"

echo "── triggers and inputs"
none "no trigger that runs with the base repository's rights on outside code" \
  "$(code $FILES | grep -n -E '^[[:space:]]*(pull_request_target|workflow_run|issue_comment|issues|discussion[a-z_]*|pull_request_review[a-z_]*):' | head -3)"
none "no secret is used (a fork's pull request cannot read them anyway)" "$(code $FILES | grep -n -E '\$\{\{[[:space:]]*secrets\.' | head -3)"
none "no text from a pull request, issue or branch name goes into a script" \
  "$(code $FILES | grep -n -E '\$\{\{[^}]*(github\.head_ref|github\.event\.(pull_request|issue|comment|review|head_commit)\.[a-z_.]*(title|body|ref|label|message|name|email))' | head -3)"

echo "── limits"
jobs="$(code $FILES | grep -c -E '^[[:space:]]+runs-on:')"
timeouts="$(code $FILES | grep -c -E '^[[:space:]]+timeout-minutes:')"
if [ "$timeouts" -ge "$jobs" ]; then ok "every job has a timeout"; else bad "a job has no timeout-minutes ($timeouts of $jobs)"; fi
none "a new push stops the older run of the same pull request" "$(for f in $FILES; do code "$f" | grep -q 'cancel-in-progress' || echo "$f"; done)"

echo "── updates"
if [ -f .github/dependabot.yml ] && grep -q 'github-actions' .github/dependabot.yml; then ok "Dependabot keeps the pinned actions up to date"
else bad ".github/dependabot.yml does not cover github-actions"; fi

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
