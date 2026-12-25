#!/usr/bin/env bash
# test-spotify-config.sh — setup/spotify-config.sh against a stand-in player.
# Nothing is installed and nobody signs in.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/setup/spotify-config.sh"
if [ "$(uname -s)" != Darwin ]; then echo "  passed: 0  failed: 0 (macOS only)"; exit 0; fi
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/bin"
PASS=0; FAIL=0
eq() {
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1 (expected '$3', got '$2')"; FAIL=$((FAIL + 1)); fi
}

# Behaves like the real one: "authenticate" saves the first sign-in, then waits
# for the second (on 0.25.2 with the workaround it never arrives). A normal
# start saves the second.
cat > "$TMP/bin/spotify_player" <<'STUB'
#!/bin/sh
[ "$1" = --version ] && { echo "spotify_player $VER"; exit 0; }
echo "run $*" >> "$LOG"
C="$HOME/.cache/spotify-player"; mkdir -p "$C"
[ -z "$DENY" ] || exit 1
case "$*" in
  *authenticate*)
    echo x > "$C/abc_token.json"
    case "$VER" in 0.25.2) exec sleep 60 ;; *) echo x > "$C/credentials.json" ;; esac ;;
  *) echo x > "$C/credentials.json" ;;
esac
STUB
printf '#!/bin/sh\necho "brew $*" >> "$LOG"\n' > "$TMP/bin/brew"
chmod +x "$TMP/bin/"*

# run <answer> [VAR=value ...] [-- args]
run() {
  local answer="$1" vars=(); shift
  while [ $# -gt 0 ] && [ "$1" != -- ]; do vars+=("$1"); shift; done
  [ $# -gt 0 ] && shift
  : > "$TMP/log"
  OUT="$(printf '%s\n' "$answer" | env VER=0.25.2 DENY= LOG="$TMP/log" HOME="$TMP/home" \
    SPOTIFY_CONFIG_NO_TTY_CHECK=1 PATH="$TMP/bin:/usr/bin:/bin" ${vars[@]+"${vars[@]}"} bash "$SCRIPT" "$@" 2>&1)"
  RC=$?
  CALLS="$(cat "$TMP/log")"
}
fresh() { rm -rf "$TMP/home"; mkdir -p "$TMP/home"; }
CACHE="$TMP/home/.cache/spotify-player"
mode() { stat -f '%Lp' "$1"; }
W='-o ap_port=443 -o login_redirect_uri=http://127.0.0.1:8989/ncspot_login authenticate'

fresh; run n
eq "says what access is granted" "$(grep -c 'change your playlists' <<<"$OUT")" 1
eq "no consent: no sign-in" "$CALLS" ""
fresh; start=$SECONDS; run y
eq "0.25.2: succeeds" "$RC" 0
eq "0.25.2: both sign-ins, with the workaround only for the first" "$CALLS" "run $W
run -o ap_port=443 -o enable_streaming=Never"
eq "0.25.2: the waiting first command is stopped" "$([ $((SECONDS - start)) -lt 30 ] && echo yes)" yes
eq "only you can open the folder" "$(mode "$CACHE")" 700
eq "only you can read the sign-ins" "$(mode "$CACHE/credentials.json")$(mode "$CACHE/abc_token.json")" 600600
run y
eq "again: nothing to do" "$RC/$CALLS" "0/"
rm "$CACHE/credentials.json"; run y
eq "only the missing sign-in is repeated" "$CALLS" "run -o ap_port=443 -o enable_streaming=Never"
fresh; run y VER=0.26.0
eq "a later version uses the normal command" "$CALLS" "run -o ap_port=443 authenticate"
fresh; run y DENY=1
eq "a failed sign-in fails" "$([ "$RC" -ne 0 ] && echo yes)" yes
fresh; run y -- --status
eq "--status changes and starts nothing" "$CALLS/$([ -e "$CACHE" ] && echo made)" "/"
fresh; run y SPOTIFY_CONFIG_NO_TTY_CHECK=
eq "without a terminal it does not sign in" "$CALLS" ""

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
