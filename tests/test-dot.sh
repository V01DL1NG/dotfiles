#!/usr/bin/env bash
# test-dot.sh — the menu runs what was chosen, and nothing else.
# Scripts are only printed (DOT_PRINT_ONLY) and HOME is a scratch folder.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/home" "$TMP/bin"
PASS=0; FAIL=0
eq() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS+1)); else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL+1)); fi; }
run() { # <stdin> [arguments]; no fzf on this PATH unless a stand-in is put there
  printf '%s\n' "$1" | env HOME="$TMP/home" PATH="$TMP/bin:/usr/bin:/bin" DOT_PRINT_ONLY=1 DOT_NO_TTY_CHECK=1 \
    DOT_PAM_FILE="$TMP/pam" /bin/bash "$ROOT/dot.sh" "${@:2}" 2>&1
}
ran() { grep '^RUN ' <<<"$OUT" | sed 's/^RUN //' | tr '\n' ';'; }

OUT="$(run '' --list)"
eq "--list shows every item and runs nothing" "$(grep -c '\./' <<<"$OUT")/$(ran)" "19/"
missing=""
for s in $(sed -n 's/^[a-z]*|[^|]*|\.\/\([^ "]*\).*/\1/p; s/^ITEMS="[a-z]*|[^|]*|\.\/\([^ "]*\).*/\1/p' "$ROOT/dot.sh"); do
  [ -f "$ROOT/$s" ] || missing="$missing $s"
done
eq "every script in the menu exists" "$missing" ""
OUT="$(run '')";      eq "Enter alone leaves" "$(ran)" ""
OUT="$(run '2')";     eq "without fzf, a number runs that item" "$(ran)" "doctor.sh;"
OUT="$(run '13 16')"; eq "several, in turn" "$(ran)" "update.sh add player;setup/dock-config.sh;"
OUT="$(run '99 x')";  eq "an odd answer runs nothing" "$(ran)" ""
# fzf, when there, is what chooses
printf '#!/bin/sh\ngrep "^theme"\n' > "$TMP/bin/fzf"; chmod +x "$TMP/bin/fzf"
OUT="$(run '')";      eq "with fzf, its choice runs" "$(ran)" "choose-profile.sh;"
printf '#!/bin/sh\nexit 130\n' > "$TMP/bin/fzf"
OUT="$(run '')";      eq "Esc in fzf runs nothing" "$(ran)" ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
