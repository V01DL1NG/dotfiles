#!/usr/bin/env bash
# test-migration-doc.sh — checks the step order and safety of docs/migration.md
# Offline and read-only. Must run on bash 3.2.
# shellcheck disable=SC2088  # ~ is literal text searched for in the guide
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
DOC="$REPO_ROOT/docs/migration.md"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }

# line <fixed string> — first line number holding it, empty if absent
line()   { grep -n -m1 -F -- "$1" "$DOC" | cut -d: -f1; }
before() {
  local a b; a="$(line "$2")"; b="$(line "$3")"
  if [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]; then pass "$1"; else fail "$1"; fi
}
has()    { check "$1" grep -qF -- "$2" "$DOC"; }

section "order"
# bootstrap runs before iTerm2 and kitty exist, so their profile files are skipped
before "profile is re-applied after the Brewfile installs the terminals" \
  'brew bundle install --file=Brewfile' './choose-profile.sh '
before "local files are copied before personal lines are added" \
  '### 8. Local files' '### 9. Personal shell lines'
step11="$(awk '/^### 11\./{s=1} /^### 12\./{s=0} s' "$DOC")"
pull="$(printf '%s\n' "$step11" | grep -n -m1 -x 'git pull' | cut -d: -f1)"
run="$(printf '%s\n' "$step11" | grep -n -m1 -F './scripts/ssh-export.sh' | cut -d: -f1)"
if [ -n "$pull" ] && [ -n "$run" ] && [ "$pull" -lt "$run" ]; then
  pass "old Mac pulls the repo before running the export"
else fail "old Mac pulls the repo before running the export"; fi

section "key export stays on this machine"
if grep -E 'ssh-export\.sh -o' "$DOC" | grep -qE '~/(Desktop|Documents)/'; then
  fail "export example writes to a folder iCloud may sync"
else pass "export example avoids Desktop and Documents"; fi
has "warns about synced folders" 'syncs'

section "commands work from any folder"
has "doctor.sh has a full path" '~/code/dotfiles/doctor.sh'

section "an old Mac that still has the flat layout"
# the guide leaves the old Mac untouched, so its local files may not be in config/
step3="$(awk '/^### 3\./{s=1} /^### 4\./{s=0} s' "$DOC")"
step8="$(awk '/^### 8\./{s=1} /^### 9\./{s=0} s' "$DOC")"
for pair in "step 3|$step3" "step 8|$step8"; do
  if grep -qF 'top of the repo' <<<"${pair#*|}"; then pass "${pair%%|*} says where the file is there"
  else fail "${pair%%|*} says where the file is there"; fi
done

section "things a clone does not bring"
has "encrypted secret files" '~/.secrets/'
has "applied roles" './role.sh apply'

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
