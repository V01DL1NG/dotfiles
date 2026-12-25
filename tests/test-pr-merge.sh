#!/usr/bin/env bash
# Tests for scripts/pr-merge.sh. gh is a stand-in: nothing is read from or sent to GitHub.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/pr-merge.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { # <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi
}
SHA="0123456789abcdef0123456789abcdef01234567"
mkdir "$TMP/bin"
# "gh pr view" answers with $TMP/pr.json; "gh pr merge" is recorded
cat > "$TMP/bin/gh" <<'STUB'
#!/bin/sh
case "$1 $2" in
  "pr view")   cat "$PRJSON" ;;
  "pr merge")  echo "merge $*" >> "$LOG" ;;
  "pr checks") echo "checks $*" >> "$LOG" ;;
esac
STUB
chmod +x "$TMP/bin/gh"

pr() { # <state> <draft> <mergeable> <status> <conclusion> <file>...  -> writes pr.json
  local state="$1" draft="$2" mergeable="$3" status="$4" conclusion="$5"; shift 5
  python3 -I - "$state" "$draft" "$mergeable" "$status" "$conclusion" "$SHA" "$@" > "$TMP/pr.json" <<'PY'
import json, sys
state, draft, mergeable, status, conclusion, sha, *files = sys.argv[1:]
checks = [] if status == "none" else [{"name": "test", "status": status, "conclusion": conclusion}]
print(json.dumps({"number": 7, "title": "a change", "state": state, "isDraft": draft == "true",
  "headRefOid": sha, "mergeable": mergeable, "additions": 3, "deletions": 1,
  "files": [{"path": f} for f in files], "statusCheckRollup": checks}))
PY
}
run() { # <stdin> <args...>
  local input="$1"; shift
  : > "$TMP/log"
  OUT="$(printf '%s' "$input" | env LOG="$TMP/log" PRJSON="$TMP/pr.json" PATH="$TMP/bin:$PATH" bash "$SCRIPT" "$@" 2>&1)"; RC=$?
  MERGED="$(grep -c '^merge ' "$TMP/log")"
}

echo "── merges"
pr OPEN false MERGEABLE COMPLETED SUCCESS README.md
run "y
" 7
eq "a green pull request, after a yes" "$RC/$MERGED" "0/1"
eq "it merges the commit it showed, squashed" "$(grep -c -- "--squash --match-head-commit $SHA" "$TMP/log")" 1
run "" 7 --yes;  eq "--yes skips the question" "$RC/$MERGED" "0/1"
run "n
" 7;             eq "a no stops it" "$RC/$MERGED" "1/0"

echo "── refuses"
pr OPEN false MERGEABLE COMPLETED FAILURE README.md;      run "" 7 --yes; eq "a failed check" "$RC/$MERGED" "1/0"
pr OPEN false MERGEABLE IN_PROGRESS "" README.md;         run "" 7 --yes; eq "checks still running" "$RC/$MERGED" "1/0"
pr OPEN false MERGEABLE none "" README.md;                run "" 7 --yes; eq "no checks at all" "$RC/$MERGED" "1/0"
pr OPEN true  MERGEABLE COMPLETED SUCCESS README.md;      run "" 7 --yes; eq "a draft" "$RC/$MERGED" "1/0"
pr OPEN false CONFLICTING COMPLETED SUCCESS README.md;    run "" 7 --yes; eq "a conflict" "$RC/$MERGED" "1/0"
pr MERGED false MERGEABLE COMPLETED SUCCESS README.md;    run "" 7 --yes; eq "one that is already merged" "$RC/$MERGED" "1/0"
run "" abc;  eq "a number that is not a number" "$RC/$MERGED" "1/0"
run "";      eq "no number" "$RC/$MERGED" "1/0"

echo "── files that decide what is protected"
pr OPEN false MERGEABLE COMPLETED SUCCESS README.md .github/workflows/test.yml
run "" 7 --yes;   eq "--yes does not skip them" "$RC/$MERGED" "1/0"
run "8
" 7;              eq "a wrong number does not merge" "$RC/$MERGED" "1/0"
run "7
" 7;              eq "typing the number does" "$RC/$MERGED" "0/1"
eq "and they were named" "$(grep -c '.github/workflows/test.yml' <<<"$OUT")" 1
for f in .githooks/pre-push scripts/lib/public-safe.sh tests/test-public-safe.sh scripts/pr-merge.sh .gitignore; do
  pr OPEN false MERGEABLE COMPLETED SUCCESS "$f"; run "" 7 --yes
  eq "$f is guarded" "$RC/$MERGED" "1/0"
done
pr OPEN false MERGEABLE COMPLETED SUCCESS docs/HANDBOOK.md scripts/sp.sh; run "" 7 --yes
eq "other files are not" "$RC/$MERGED" "0/1"

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
