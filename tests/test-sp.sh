#!/usr/bin/env bash
# Tests for scripts/sp.sh, the wrapper: mmm is a stand-in. The commands themselves
# are tested in MMM_CLI (tests/test-sp.sh).
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SP="$REPO_ROOT/scripts/sp.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { # <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi
}
mkdir -p "$TMP/bin" "$TMP/home" "$TMP/fake/scripts"
printf '#!/bin/sh\necho "mmm $*"\n' > "$TMP/bin/mmm"; chmod +x "$TMP/bin/mmm"
# a copy of the wrapper beside a stand-in sp-find.sh
cp "$SP" "$TMP/fake/scripts/sp.sh"
printf '#!/bin/sh\necho "find $*"\n' > "$TMP/fake/scripts/sp-find.sh"
run() { OUT="$(env HOME="$TMP/home" PATH="$TMP/bin:/usr/bin:/bin" bash "$TMP/fake/scripts/sp.sh" "$@" 2>&1)"; RC=$?; }

run;               eq "no arguments run the status" "$OUT" "mmm sp"
run toggle;        eq "commands go to mmm sp" "$OUT" "mmm sp toggle"
run seek +15;      eq "arguments are kept" "$OUT" "mmm sp seek +15"
run find rock now; eq "find runs sp-find.sh" "$OUT" "find rock now"
run dash;          eq "dash opens mmm" "$OUT" "mmm "
run help;          eq "help adds find and dash" "$(grep -c -E '^  (find|dash) ' <<<"$OUT")" 2
rm "$TMP/bin/mmm"
run next;          eq "says when mmm is missing" "$RC/$(grep -c 'mmm is not installed' <<<"$OUT")" "1/1"

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
