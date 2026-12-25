#!/usr/bin/env bash
# test-bootstrap-bash.sh — bootstrap.sh asks before installing a newer bash.
# brew is a stand-in; nothing is installed. Runs under bash 3.2 too.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS+1)); else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL+1)); fi; }
mkdir "$TMP/bin"
printf '#!/bin/sh\nexit 0\n' > "$TMP/newer"; chmod +x "$TMP/newer"
# brew "installs" by making the newer bash appear
printf '#!/bin/sh\necho "$*" >> "%s/calls"\ncp "%s/newer" "%s/bin/bash4"\n' "$TMP" "$TMP" "$TMP" > "$TMP/bin/brew"
chmod +x "$TMP/bin/brew"
ask() { # <answer> <candidate>
  rm -f "$TMP/calls"
  OUT="$(printf '%s\n' "$1" | env BOOTSTRAP_SOURCE_ONLY=1 BASH_CANDIDATES="$2" PATH="$TMP/bin:/usr/bin:/bin" \
    /bin/bash -c '. "$0/bootstrap.sh"; install_bash' "$ROOT" 2>&1)"
  RC=$?
  CALLS="$(cat "$TMP/calls" 2>/dev/null)"
}
ask "" "$TMP/newer";     eq "already there: nothing is installed" "$RC/$CALLS" "0/"
ask n "$TMP/bin/bash4";  eq "no: stops, installs nothing" "$([ $RC -ne 0 ] && echo stop)/$CALLS" "stop/"
ask "" "$TMP/bin/bash4"; eq "Enter: installs it" "$RC/$CALLS" "0/install bash"
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
