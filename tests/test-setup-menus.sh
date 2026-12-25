#!/usr/bin/env bash
# test-setup-menus.sh — the questions of the Dock, macOS, SSH and tmux scripts:
# what each answer sets, and what is kept when nothing is answered.
# Everything is a dry run or only sets variables; HOME is a scratch folder.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ "$(uname -s)" = Darwin ] || { echo "skipped: macOS only"; exit 0; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; mkdir -p "$TMP/home"
PASS=0; FAIL=0
eq() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS+1)); else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL+1)); fi; }
NEW_BASH=""
for b in /opt/homebrew/bin/bash /usr/local/bin/bash; do [ -x "$b" ] && { NEW_BASH="$b"; break; }; done

# in <bash> <input> <code>: no fzf on PATH, so the numbered lists answer
in_() {
  local sh="$1" input="$2" code="$3"
  printf '%b' "$input" | env HOME="$TMP/home" PATH=/usr/bin:/bin:/usr/sbin:/sbin "$sh" -c "$code" "$ROOT" 2>/dev/null
}

echo "── Dock (bash 3.2)"
DOCK='DOCK_CONFIG_SOURCE_ONLY=1 . "$0/setup/dock-config.sh"; dock_variant_stage >/dev/null; echo "$DOCK_POSITION $DOCK_AUTOHIDE $DOCK_CLEAR"'
eq "answers are taken in order" "$(in_ /bin/bash '2\n2\n2\n' "$DOCK")" "left yes no"
eq "no answer keeps the defaults" "$(in_ /bin/bash '' "$DOCK")" "bottom no yes"
ROLE='DOCK_CONFIG_SOURCE_ONLY=1 . "$0/setup/dock-config.sh"; dock_customise_role() { echo "role:$1"; }; dock_customise | grep "^role:" | tr "\n" " "'
eq "Both configures both" "$(in_ /bin/bash '3\n' "$ROLE")" "role:work role:personal "
eq "no answer configures neither" "$(in_ /bin/bash '' "$ROLE")" ""

echo "── macOS settings (dry run)"
mac() { in_ /bin/bash "$1" '/bin/bash "$0/setup/macos-defaults.sh" --dry-run' | grep -c 'defaults write'; }
minimal="$(mac '1\n')"; all="$(mac '2\n')"
eq "Minimal applies some" "$([ "$minimal" -gt 0 ] && echo yes)" yes
eq "Opinionated applies more" "$([ "$all" -gt "$minimal" ] && echo yes)" yes
eq "no answer applies nothing" "$(mac '')" 0

echo "── SSH key questions (bash 3.2 is enough for this part)"
KEY='SSH_CONFIG_SOURCE_ONLY=1 . "$0/setup/ssh-config.sh"; DRY_RUN=true; AUTH_METHOD=file; stage_keygen >/dev/null; echo "$KEYGEN_TYPE $KEYGEN_PASSPHRASE"'
if [ -n "$NEW_BASH" ]; then
  # name and comment are typed answers, given as empty lines; Esc is a menu_pick that fails
  ESC=${KEY/'DRY_RUN=true;'/'DRY_RUN=true; menu_pick() { return 1; };'}
  eq "Esc: ed25519, with a passphrase" "$(in_ "$NEW_BASH" '\n\n' "$ESC")" "ed25519 yes"
  eq "answers are taken" "$(in_ "$NEW_BASH" '\n2\n\n2\n' "$KEY")" "rsa no"

  echo "── tmux (needs bash 4+)"
  T='export TMUX_CONFIG_SOURCE_ONLY=1; . "$0/setup/tmux-config.sh"; ENABLED=(); DISABLED=()'
  PICK="$T; if fzf_toggle_stage >/dev/null; then echo \"kept \${#ENABLED[@]}\"; else echo skipped; fi"
  eq "no answer skips, it does not disable everything" "$(in_ "$NEW_BASH" '' "$PICK")" skipped
  eq "Skip skips" "$(in_ "$NEW_BASH" '3\n' "$PICK")" skipped
  eq "Full enables features" "$(in_ "$NEW_BASH" '1\n' "$PICK" | grep -c '^kept [1-9]')" 1
  VARS="$T; _apply_preset full; variant_stage >/dev/null; echo \"\${VARIANTS[prefix]} \${VARIANTS[border_style]} \${VARIANTS[scrollback]}\""
  eq "no answer keeps the tmux defaults" "$(in_ "$NEW_BASH" '' "$VARS")" "C-a double 10000"
  eq "tmux answers are taken" "$(in_ "$NEW_BASH" '2\n3\n1\n2\n1\n1\n1\n1\n' "$VARS")" "C-b heavy 50000"
else
  echo "  skipped: no bash 4+"
fi
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
