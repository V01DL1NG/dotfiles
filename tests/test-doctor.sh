#!/usr/bin/env bash
# Tests for doctor.sh: the tmux section, --only, --quiet, and the list of fixes at the end.
# tmux is a stand-in and HOME is a temporary folder: no real server or config is read.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "$TMP" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq()  { if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1)); else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi; }
has() { if grep -qF -- "$2" <<<"$OUT"; then echo "  ✓ $1"; PASS=$((PASS + 1)); else echo "  ✗ $1: no '$2' in output"; FAIL=$((FAIL + 1)); fi; }
lacks() { if grep -qF -- "$2" <<<"$OUT"; then echo "  ✗ $1: found '$2'"; FAIL=$((FAIL + 1)); else echo "  ✓ $1"; PASS=$((PASS + 1)); fi; }

mkdir -p "$TMP/bin" "$TMP/co/config"
# the stand-in, steered by environment variables
cat > "$TMP/bin/tmux" <<'STUB'
#!/bin/sh
case "$*" in
  *source-file*)     [ -z "$PARSE_OUT" ] || echo "$PARSE_OUT"; exit "${PARSE_RC:-0}" ;;
  *kill-server*)     exit 0 ;;
  *display-message*) [ -n "$T_START" ] || exit 1; echo "$T_START" ;;
  *show-option*)     [ -z "$T_LOADED" ] || echo "$T_LOADED" ;;
  *list-keys*)       [ -z "$T_KEYS" ] || echo "$T_KEYS" ;;
esac
STUB
chmod +x "$TMP/bin/tmux"

CONF="$TMP/co/config/tmux.conf"; : > "$CONF"
touch -t 202601010000 "$CONF"                 # the config last changed on 2026-01-01
CHANGED="$(stat -f %m "$CONF" 2>/dev/null || stat -c %Y "$CONF")"
OLD=$((CHANGED - 1000)); NEW=$((CHANGED + 1000))
KEY_MMM="bind-key -T prefix P if-shell \"test -x /h/.local/bin/mmm\" { run-shell mmm }"
KEY_OLD="bind-key -T prefix P if-shell \"test -x /h/.tmux/now-playing.sh\" { run-shell old }"

fresh_home() { H="$TMP/h$1"; rm -rf "$H"; mkdir -p "$H/.local/bin"; ln -s "$CONF" "$H/.tmux.conf"; }
# doc [doctor args…] — runs with the environment of the caller's variables; sets OUT and RC
doc() {
  OUT="$(env HOME="$H" PATH="$TMP/bin:$PATH" PARSE_OUT="${PARSE_OUT:-}" PARSE_RC="${PARSE_RC:-0}" \
    T_START="${T_START:-}" T_LOADED="${T_LOADED:-}" T_KEYS="${T_KEYS:-}" \
    bash "$REPO_ROOT/doctor.sh" "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g')"
  RC=${PIPESTATUS[0]:-0}
}
reset() { unset PARSE_OUT PARSE_RC T_START T_LOADED T_KEYS; }
rc_of() { # re-run for the exit code alone (a pipe in doc() hides it)
  env HOME="$H" PATH="$TMP/bin:$PATH" PARSE_OUT="${PARSE_OUT:-}" PARSE_RC="${PARSE_RC:-0}" \
    T_START="${T_START:-}" T_LOADED="${T_LOADED:-}" T_KEYS="${T_KEYS:-}" \
    bash "$REPO_ROOT/doctor.sh" "$@" >/dev/null 2>&1; echo $?
}

echo "── tmux: all well"
reset; fresh_home a; T_START=$OLD; T_LOADED=$NEW; T_KEYS="$KEY_MMM"
echo "x" > "$H/.local/bin/mmm"; chmod +x "$H/.local/bin/mmm"
doc --only tmux
has   "the link is recognised" "linked to a dotfiles checkout"
has   "the config parses" "the config parses"
has   "a tmux that loaded the current config passes" "has loaded the current config"
has   "prefix P opens mmm" "prefix P opens the media player"
has   "no warnings" "0 warnings"
lacks "no fix list" "Fix:"

echo "── tmux: a stale running server"
reset; fresh_home b; T_START=$OLD; T_LOADED=$OLD
doc --only tmux
has "the config changed after it was loaded" "has not loaded the current config"
has "the fix is listed" "tmux source-file ~/.tmux.conf"
reset; fresh_home b2; T_START=$OLD            # an older config: no stamp, the server's start counts
doc --only tmux
has "without a stamp, the start time is used" "has not loaded the current config"
reset; fresh_home b3; T_START=$NEW
doc --only tmux
has "a server that started after the change is fine" "has loaded the current config"

echo "── tmux: the media key"
reset; fresh_home c; T_START=$OLD; T_LOADED=$NEW; T_KEYS="$KEY_OLD"
echo "x" > "$H/.local/bin/mmm"; chmod +x "$H/.local/bin/mmm"
doc --only tmux
has "an old binding is flagged once mmm is installed" "prefix P still runs an older binding"
reset; fresh_home c2; T_START=$OLD; T_LOADED=$NEW; T_KEYS="$KEY_OLD"
doc --only tmux
lacks "but not when mmm is not installed" "older binding"

echo "── tmux: not running, broken, not linked"
reset; fresh_home d
doc --only tmux
has   "no server: said, not a warning" "tmux is not running"
has   "no server: 0 warnings" "0 warnings"
reset; fresh_home e; PARSE_RC=1; PARSE_OUT="$H/.tmux.conf:12: unknown command: bnid"
doc --only tmux
has "a parse error is a failure" "the config has an error"
eq  "and the exit code is 1" "$(rc_of --only tmux)" 1
reset; fresh_home f; rm "$H/.tmux.conf"; echo "set -g mouse on" > "$H/.tmux.conf"
doc --only tmux
has "a plain file is not the repo's config" "not linked to the repo's config"
reset; fresh_home g; rm "$H/.tmux.conf"
doc --only tmux
has "a missing config" "~/.tmux.conf is missing"

echo "── options"
reset; fresh_home h; T_START=$OLD; T_LOADED=$NEW
doc --only tmux --quiet
lacks "--quiet hides what passed" "✓"
lacks "--quiet hides the banner" "Dotfiles Doctor"
lacks "--quiet hides a section with nothing to say" "tmux"
reset; fresh_home h2; T_START=$OLD; T_LOADED=$OLD
doc --only tmux --quiet
has   "--quiet shows a section that has a warning" "tmux"
has   "and its warning" "has not loaded the current config"
doc --list
has "--list names the sections" "tmux"
eq  "--only with an unknown name stops" "$(rc_of --only nonsense)" 2
eq  "an unknown option stops" "$(rc_of --nonsense)" 2
eq  "--only without a name stops" "$(rc_of --only)" 2
doc --only tmux,nonsense; eq "one unknown name in a list stops it" "$RC" 2
doc --help; has "--help says how to use it" "--only"

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
