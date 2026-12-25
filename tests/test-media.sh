#!/usr/bin/env bash
# test-media.sh — what the tmux bar shows, and where a click on it goes.
# Players are stand-ins: nothing real is queried or opened.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/now-playing.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/bin"
PASS=0; FAIL=0

eq() {
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1 (expected '$3', got '$2')"; FAIL=$((FAIL + 1)); fi
}

# SPOTIFY / MUSIC: the track while that player plays; empty means not playing.
# SRC, RATE, TITLE: what macOS reports. TAB: a SoundCloud tab matching TITLE.
cat > "$TMP/bin/osascript" <<'STUB'
#!/bin/sh
case "$*" in
  *'"Spotify"'*'set position_ to'*) echo "asked Spotify" >> "$LOG.asks"; [ -n "$SP_INFO" ] && printf '%b\n' "$SP_INFO" ;;
  *'"Music"'*'set position_ to'*)   [ -n "$MU_INFO" ] && printf '%b\n' "$MU_INFO" ;;
  *'then tell application'*) echo "do $2" >> "$LOG" ;;
  *'"Spotify" is running'*) echo true ;;
  *'"Music" is running'*)   echo true ;;
  *'tell application "Spotify"'*) printf '%s\n' "$SPOTIFY" ;;
  *'tell application "Music"'*)   printf '%s\n' "$MUSIC" ;;
  "- "*) { echo "ARGS $*"; cat; } >> "$LOG.script"; printf '%s\n' "$TAB" ;;
esac
STUB
cat > "$TMP/bin/nowplaying-cli" <<'STUB'
#!/bin/sh
[ -z "$SLOW" ] || sleep "$SLOW"
case "$*" in
  get-raw) [ -n "$SRC" ] && printf '{\n  "kMRMediaRemoteNowPlayingInfoClientBundleIdentifier" : "%s",\n}\n' "$SRC" ;;
  'get playbackRate title') echo "$RATE"; printf '%s\n' "$TITLE" ;;
esac
STUB
printf '#!/bin/sh\necho "open $*" >> "$LOG"\n' > "$TMP/bin/open"
printf '#!/bin/sh\necho "tmux $*" >> "$LOG"\n' > "$TMP/bin/tmux"
chmod +x "$TMP/bin/"*

# run [VAR=value ...] [-- script args]
run() {
  local vars=()
  while [ $# -gt 0 ] && [ "$1" != -- ]; do vars+=("$1"); shift; done
  [ $# -gt 0 ] && shift
  : > "$TMP/log"; : > "$TMP/log.script"
  OUT="$(env SP_INFO= MU_INFO= SPOTIFY= MUSIC= SRC= RATE=0 TITLE= TAB= LOG="$TMP/log" PATH="$TMP/bin:$PATH" \
    ${vars[@]+"${vars[@]}"} bash "$SCRIPT" "$@" 2>&1)"
  CALLS="$(cat "$TMP/log")"
}
BRAVE=com.brave.Browser

echo "── what the bar shows"
run "SPOTIFY=Artist - Song" SRC=$BRAVE TITLE=Other
eq "Spotify wins over a paused browser macOS still reports" "$OUT" "Artist - Song"
run "MUSIC=Band - Tune"
eq "Apple Music" "$OUT" "Band - Tune"
run SRC=$BRAVE RATE=0 TITLE=Paused "TAB=Paused by Someone"
eq "paused media is not shown" "$OUT" ""
run SRC=$BRAVE RATE=1 TITLE=Private
eq "browser media that is not SoundCloud is not shown" "$OUT" ""
run SRC=$BRAVE RATE=1 TITLE=Track "TAB=Track by Someone | SoundCloud"
eq "SoundCloud in a browser" "$OUT" "Track by Someone"
# both can play at once; macOS names the browser (rate 1) while Spotify says "playing" too
run "SPOTIFY=Artist - Song" SRC=$BRAVE RATE=1 TITLE=Track "TAB=Track by Someone | SoundCloud"
eq "a playing SoundCloud tab wins over Spotify" "$OUT" "Track by Someone"
run "MUSIC=Band - Tune" SRC=$BRAVE RATE=1 TITLE=Track "TAB=Track by Someone | SoundCloud"
eq "and over Apple Music" "$OUT" "Track by Someone"
run "SPOTIFY=Artist - Song" SRC=$BRAVE RATE=0 TITLE=Track "TAB=Track by Someone | SoundCloud"
eq "a paused SoundCloud tab does not" "$OUT" "Artist - Song"
run "SPOTIFY=Artist - Song" SRC=$BRAVE RATE=1 TITLE=Private
eq "browser media that is not SoundCloud does not either" "$OUT" "Artist - Song"
run "SPOTIFY=Artist - Song" SRC=com.colliderli.iina RATE=1 TITLE=Film
eq "nor does another player macOS reports" "$OUT" "Artist - Song"
run "SPOTIFY=Artist - Song" SRC=org.mozilla.firefox RATE=1 TITLE=Track
eq "nor a Firefox tab, which cannot be checked" "$OUT" "Artist - Song"
run SRC=org.mozilla.firefox RATE=1 TITLE=Private
eq "Firefox titles cannot be checked, so none is shown" "$OUT" ""
run SRC=com.colliderli.iina RATE=1 TITLE=Film
eq "other players still show their title" "$OUT" "Film"
run "SPOTIFY=#[fg=red]#(id)"
eq "a title cannot add tmux formatting" "$OUT" "##[fg=red]##(id)"
run SRC=$BRAVE RATE=1 'TITLE=x" & (do shell script "id") & "' "TAB=x"
eq "a web title is passed as an argument, never as script" "$(grep -v '^ARGS' "$TMP/log.script" | grep -c 'do shell script')" "0"

echo "── tmux.conf and themes"
for path in "$REPO_ROOT/config/tmux.conf" "$REPO_ROOT"/themes/styles/*/tmux.conf; do
  f="${path#"$REPO_ROOT/"}"
  eq "$f: the now-playing part is clickable" "$(grep '^set -g @seg_nowplaying' "$REPO_ROOT/$f" | grep -c 'range=user|media.*norange')" "1"
done
if command -v tmux >/dev/null 2>&1; then
  S="media-test-$$"
  HOME="$TMP" tmux -L "$S" -f /dev/null new-session -d
  HOME="$TMP" tmux -L "$S" source-file "$REPO_ROOT/config/tmux.conf" >/dev/null 2>&1
  bound="$(tmux -L "$S" list-keys -T root MouseDown1Status 2>/dev/null)"
  popupkey="$(tmux -L "$S" list-keys -T prefix P 2>/dev/null)"
  tmux -L "$S" kill-server
  eq "the popup gets the theme's colours" "$(grep -c "run-shell.*display-popup.*-S .*#{@popup_border}.*-s .*#{@popup_style}" <<<"$popupkey")" "1"
  eq "prefix P opens mmm, or says how to get it" "$(grep -c 'test -x.*local/bin/mmm.*display-popup.*-w 95%.*local/bin/mmm.*update.sh add player' <<<"$popupkey")" "1"
  eq "so does a click on the media part" "$(grep -c 'mouse_status_range.*media.*local/bin/mmm.*update.sh add player' <<<"$bound")" "1"
  eq "other clicks still switch windows" "$(grep -c 'switch-client -t =' <<<"$bound")" "1"
fi

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
