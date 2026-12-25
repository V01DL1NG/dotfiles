#!/usr/bin/env bash
# Tests for "profile.sh push": a container can hold shell config, so it goes up as a secret
# gist unless --public is given. gh is a stand-in: nothing is uploaded.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { # <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi
}
mkdir "$TMP/bin" "$TMP/home"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$LOG"\necho https://gist.github.com/x/abc\n' > "$TMP/bin/gh"
chmod +x "$TMP/bin/gh"
echo '#!/bin/sh' > "$TMP/c.sh"
asked_public() { # [option]: 1 when gh was asked for a public gist
  : > "$TMP/log"
  env LOG="$TMP/log" HOME="$TMP/home" PATH="$TMP/bin:$PATH" bash "$REPO_ROOT/scripts/profile.sh" push "$TMP/c.sh" "$@" >/dev/null 2>&1
  grep -c -- '--public' "$TMP/log"
}
echo "── push"
eq "a secret gist by default" "$(asked_public)" 0
eq "--public asks for a public one" "$(asked_public --public)" 1
eq "--private is still accepted" "$(asked_public --private)" 0

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
