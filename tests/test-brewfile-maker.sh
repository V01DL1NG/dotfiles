#!/usr/bin/env bash
# test-brewfile-maker.sh — drives the real brewfile-maker.sh picker
# Runs fzf inside a private tmux server on copies of the Brewfiles.
# Never calls brew. Must run on bash 3.2.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

for tool in fzf tmux; do
  command -v "$tool" >/dev/null 2>&1 || { echo "$tool not found — skipping"; exit 0; }
done

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
SOCKET="bfm-test-$$"
T() { tmux -L "$SOCKET" -f /dev/null "$@"; }
trap 'T kill-server >/dev/null 2>&1; rm -rf "$TMP"' EXIT

new_repo() {
  REPO="$TMP/$1"; mkdir -p "$REPO/Brewfile.d" "$REPO/scripts"
  cp "$REPO_ROOT/Brewfile" "$REPO/"
  cp "$REPO_ROOT/scripts/brewfile-maker.sh" "$REPO/scripts/"
  cp "$REPO_ROOT/Brewfile.d/core" "$REPO_ROOT/Brewfile.d/dev" "$REPO/Brewfile.d/"
}

# wait_for <command...> — polls for up to 15 seconds
wait_for() {
  local i=0
  while [ "$i" -lt 150 ]; do
    if "$@" >/dev/null 2>&1; then return 0; fi
    sleep 0.1; i=$((i + 1))
  done
  return 1
}
picker_up() { T capture-pane -p | grep -qE '[0-9]+/[0-9]+'; }

# drive "<maker args>" [key...] — runs the picker, sends the keys, waits for exit; sets RC
drive() {
  local args="$1" key; shift
  T kill-server >/dev/null 2>&1; rm -f "$REPO/rc" "$REPO/log"
  T new-session -d -x 150 -y 45 \
    "env FZF_DEFAULT_OPTS= PATH='${RUN_PATH:-$PATH}' bash '$REPO/scripts/brewfile-maker.sh' $args >'$REPO/log' 2>&1; echo \$? >'$REPO/rc'; sleep 60"
  if [ $# -gt 0 ]; then
    wait_for picker_up || fail "picker did not open ($args)"
    sleep 0.5   # let the load bindings finish
    for key in "$@"; do T send-keys "$key"; sleep 0.3; done
  fi
  wait_for test -s "$REPO/rc" || fail "script did not finish ($args)"
  RC="$(cat "$REPO/rc" 2>/dev/null)"
  T kill-server >/dev/null 2>&1
}

entries() { grep -E '^(tap|brew|cask|vscode) ' "$1" | LC_ALL=C sort; }
count()   { entries "$1" | wc -l | tr -d ' '; }
junk()    { grep -vE '^[[:space:]]*(#.*)?$' "$1" | grep -vE '^(tap|brew|cask|vscode) "[^"]+"(,.*)?$'; }

# ════════════════════════════════════════════════
section "saving a preset unchanged keeps every entry"
for p in core dev; do
  new_repo "same-$p"
  drive "$p" Enter
  eq "$p: same entries, including ones not in the root Brewfile" \
    "$(entries "$REPO/Brewfile.d/$p")" "$(entries "$REPO_ROOT/Brewfile.d/$p")"
  eq "$p: no malformed lines" "$(junk "$REPO/Brewfile.d/$p")" ""
  eq "$p: one heading per type" "$(grep -cE '^# (tap|brew|cask|vscode)$' "$REPO/Brewfile.d/$p")" \
    "$(entries "$REPO/Brewfile.d/$p" | cut -d' ' -f1 | sort -u | wc -l | tr -d ' ')"
done

section "--from copies a preset"
new_repo from
drive "mine --from dev" Enter
eq "new preset matches the source" "$(entries "$REPO/Brewfile.d/mine")" "$(entries "$REPO_ROOT/Brewfile.d/dev")"
check "source is untouched" cmp "$REPO/Brewfile.d/dev" "$REPO_ROOT/Brewfile.d/dev"

section "changing the selection"
new_repo drop
drive core Tab Enter       # the cursor starts on the first, selected entry
eq "Tab removes one entry" "$(count "$REPO/Brewfile.d/core")" "$(($(count "$REPO_ROOT/Brewfile.d/core") - 1))"
new_repo add
drive core C-u y t - d l p Tab Enter
eq "search and Tab adds one entry" "$(count "$REPO/Brewfile.d/core")" "$(($(count "$REPO_ROOT/Brewfile.d/core") + 1))"
check "the added entry is written correctly" grep -qx 'brew "yt-dlp"' "$REPO/Brewfile.d/core"
new_repo blank
drive fresh Tab Enter
eq "blank preset: one Tab gives one entry" "$(count "$REPO/Brewfile.d/fresh")" "1"
eq "blank preset: no malformed lines" "$(junk "$REPO/Brewfile.d/fresh")" ""

section "lines are kept as written"
new_repo verbatim
printf 'brew "ghidra"\nbrew "my-own-tool", args: ["HEAD"]\ntap "someone/tools"\n' > "$REPO/Brewfile.d/odd"
echo 'cask "ghidra"' >> "$REPO/Brewfile"
cp "$REPO/Brewfile.d/odd" "$TMP/odd.orig"
drive odd Enter
eq "options, taps and same-named types survive" "$(entries "$REPO/Brewfile.d/odd")" "$(entries "$TMP/odd.orig")"

section "lines that carry code are not copied"
new_repo hostile
{
  printf 'brew "fine"\n'
  printf 'brew "good-one", args: ["HEAD"], link: false  # a comment\n'
  printf 'brew "evil" ; system("touch %s")\n' "$TMP/pwned"
  printf 'brew "inter#{system(%s)}polated"\n' "'touch $TMP/pwned'"
  printf 'cask "x", postinstall: system("touch %s")\n' "$TMP/pwned"
  printf 'brew "y", args: [`touch %s`]\n' "$TMP/pwned"
  # a TAB inside a name splits a picker row: the tail would look like a line of its own
  printf 'brew "a\tbrew \"b\" ; system(%s)"\n' "'touch $TMP/pwned'"
  printf 'brew "ctl\033x"\n'
  printf 'brew "t", args: ["a\tb"]\n'
  printf 'brew "sp ace"\n'
} > "$REPO/Brewfile.d/mixed"
drive mixed Enter
check "the two plain entries are kept" grep -q 'brew "good-one", args: \["HEAD"\], link: false' "$REPO/Brewfile.d/mixed"
eq "only the plain entries are kept" "$(grep -c -E '^(brew|cask|tap|vscode) ' "$REPO/Brewfile.d/mixed")" "2"
eq "nothing with code in it is written" "$(grep -c -E 'system|#\{|`' "$REPO/Brewfile.d/mixed")" "0"
check "and nothing ran" test ! -e "$TMP/pwned"

section "cancel and errors leave the preset alone"
new_repo cancel
drive dev Escape
eq "Escape: exit 0" "$RC" "0"
check "Escape: preset unchanged" cmp "$REPO/Brewfile.d/dev" "$REPO_ROOT/Brewfile.d/dev"
new_repo broken
mkdir "$REPO/bin"; printf '#!/bin/sh\ncat >/dev/null\necho "fzf: unknown action" >&2\nexit 2\n' > "$REPO/bin/fzf"
chmod +x "$REPO/bin/fzf"
RUN_PATH="$REPO/bin:$PATH" drive dev
eq "fzf error: exit 1" "$RC" "1"
check "fzf error: preset unchanged" cmp "$REPO/Brewfile.d/dev" "$REPO_ROOT/Brewfile.d/dev"

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
