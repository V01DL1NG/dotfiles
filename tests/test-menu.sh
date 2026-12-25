#!/usr/bin/env bash
# test-menu.sh — scripts/lib/menu.sh, under bash 3.2. fzf is a stand-in.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; mkdir "$TMP/bin"
PASS=0; FAIL=0
eq() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS+1)); else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL+1)); fi; }
ask() { # <input> <menu_pick arguments...>
  local input="$1"; shift
  printf '%b' "$input" | env PATH="$TMP/bin:/usr/bin:/bin" /bin/bash -c '
    set -euo pipefail; . "$0/scripts/lib/menu.sh"
    [ -z "${FORCE_FZF:-}" ] || _menu_has_fzf() { true; }
    if menu_pick "$@" 2>/dev/null; then echo "$MENU_CHOICE"; else echo none; fi' "$ROOT" "$@"
}
eq "a number chooses" "$(ask '2\n' Q a b c)" 2
eq "an odd answer is asked again" "$(ask 'x\n9\n\n3\n' Q a b c)" 3
eq "no more input: nothing chosen" "$(ask '' Q a b)" none
printf '#!/bin/sh\nhead -n 1\n' > "$TMP/bin/fzf"; chmod +x "$TMP/bin/fzf"
eq "piped input is never sent to fzf" "$(ask '2\n' Q a b)" 2
eq "fzf: the first line is the default, by its own number" "$(FORCE_FZF=1 ask '' -d 3 Q a b c)" 3
printf '#!/bin/sh\nexit 130\n' > "$TMP/bin/fzf"
eq "fzf: Esc chooses nothing" "$(FORCE_FZF=1 ask '' Q a b)" none
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
