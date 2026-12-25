#!/usr/bin/env bash
# Tests for scripts/sp-find.sh. spotify_player is a stand-in and HOME is a
# temporary folder: no account, network or music is touched.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIND="$REPO_ROOT/scripts/sp-find.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { # <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi
}
CACHE="$TMP/home/.cache/spotify-player"
mkdir -p "$TMP/bin" "$CACHE"
cat > "$TMP/bin/spotify_player" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$LOG"
printf '%s' "$ANSWER"
STUB
chmod +x "$TMP/bin/spotify_player"
run() { : > "$TMP/log"; OUT="$(env HOME="$TMP/home" LOG="$TMP/log" ANSWER="${ANSWER:-}" PATH="$TMP/bin:$PATH" bash "$FIND" "$@" 2>&1)"; RC=$?; }

echo "── sign-in"
run --search song
eq "never starts a sign-in" "$(wc -c < "$TMP/log" | tr -d ' ')$(grep -c 'sign in first' <<<"$OUT")" 01
echo x > "$CACHE/credentials.json"; echo x > "$CACHE/a_token.json"

echo "── library"
cat > "$CACHE/SavedTracks_cache.json" <<'JSON'
{"spotify:track:abc":{"id":"abc","name":"Bad\u001b]0;x\u0007\tName\nTwo","artists":[{"name":"A"},{"name":"B"}]},
 "x":{"id":"a;rm -rf","name":"bad id","artists":[]}}
JSON
echo '[{"Playlist":{"id":"pl1","name":"Mine","owner":["me","id"]}}]' > "$CACHE/Playlists_cache.json"
echo 'not json' > "$CACHE/SavedAlbums_cache.json"
run --library
eq "lists tracks and playlists, skips a broken file" "$RC/$(cut -f1,2 <<<"$OUT" | tr '\t\n' '  ')" "0/spotify:track:abc track spotify:playlist:pl1 playlist "
eq "names cannot add columns or terminal codes" "$(awk -F'\t' 'NF!=4' <<<"$OUT" | wc -l | tr -d ' ')$(grep -c $'\033' <<<"$OUT")" 00

echo "── search"
ANSWER='{"tracks":[{"id":"t1","name":"Song","artists":[{"name":"Band"}]}],"albums":[]}' run --search '-h "q"'
eq "shows the result" "$OUT" "$(printf 'spotify:track:t1\ttrack\tSong\tBand')"
eq "the query cannot become an option" "$(grep -c -- 'search -- -h "q"$' "$TMP/log")" 1
ANSWER='oops' run --search song
eq "an unreadable answer is a message without a URI" "$(cut -f1,3 <<<"$OUT")" "$(printf '\tthe answer could not be read')"

# a search that never answers (an expired sign-in waits for a browser) is stopped
cat > "$TMP/bin/spotify_player" <<'STUB'
#!/bin/sh
exec sleep 30
STUB
start=$SECONDS
SPFIND_TIMEOUT=1 run --search song
eq "a search with no answer ends with a message" "$(cut -f1,3 <<<"$OUT")" "$(printf '\tno answer: the Spotify sign-in may have expired (spotify_player authenticate)')"
eq "and does not wait for it" "$((SECONDS - start < 10))" 1
printf '#!/bin/sh\nexit 3\n' > "$TMP/bin/spotify_player"
run --search song
eq "a failed search is still reported as failed" "$(cut -f3 <<<"$OUT")" "the search failed; try again"

# a search that exits 143 on its own failed; only the timeout's own stop is "no answer"
printf '#!/bin/sh\nexit 143\n' > "$TMP/bin/spotify_player"
run --search song
eq "exit 143 of its own is a failed search, not a timeout" "$(cut -f3 <<<"$OUT")" "the search failed; try again"

# a timeout that is not a positive whole number falls back to the default
cat > "$TMP/bin/spotify_player" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$LOG"
printf '%s' "$ANSWER"
STUB
GOOD='{"tracks":[{"id":"t1","name":"Song","artists":[{"name":"Band"}]}],"albums":[]}'
for bad in abc 0 -5 1.5 ""; do
  ANSWER="$GOOD" SPFIND_TIMEOUT="$bad" run --search song
  eq "SPFIND_TIMEOUT='$bad' still searches" "$OUT" "$(printf 'spotify:track:t1\ttrack\tSong\tBand')"
done

# no helper file is left behind, whether the search answers or is stopped
mkdir "$TMP/tmpdir"
ANSWER="$GOOD" TMPDIR="$TMP/tmpdir" run --search song
printf '#!/bin/sh\nexec sleep 30\n' > "$TMP/bin/spotify_player"
TMPDIR="$TMP/tmpdir" SPFIND_TIMEOUT=1 run --search song
eq "no file is left in the temporary folder" "$(ls -A "$TMP/tmpdir" | wc -l | tr -d ' ')" 0

# a stopped search takes everything it started with it, and a stuck one is forced
# (stubs use a distinct sleep length, so a leftover can be told from anything else)
# how many are left; a process that was just stopped may need a moment to be gone
left() {
  local i n
  for i in 1 2 3 4 5 6 7 8 9 10; do
    n="$(ps -axo args= | awk -v n="$1" '$1 == "sleep" && $2 == n' | wc -l | tr -d ' ')"
    [ "$n" = 0 ] && break
    sleep 0.1
  done
  echo "$n"
}
# the search is a shell that starts a helper (not an exec): the helper holds the output open
printf '#!/bin/sh\nsleep 8.31\n' > "$TMP/bin/spotify_player"
start=$SECONDS
SPFIND_TIMEOUT=1 run --search song
eq "a helper that keeps the output open does not delay the stop" "$((SECONDS - start < 6))" 1
eq "and the message is still the timeout's" "$(cut -f3 <<<"$OUT")" "no answer: the Spotify sign-in may have expired (spotify_player authenticate)"
eq "and the helper is gone" "$(left 8.31)" 0
# the search ignores SIGTERM
printf '#!/bin/sh\ntrap "" TERM\nsleep 8.32\n' > "$TMP/bin/spotify_player"
start=$SECONDS
SPFIND_TIMEOUT=1 run --search song
eq "a search that ignores SIGTERM is forced to stop" "$((SECONDS - start < 6))" 1
eq "and reported as no answer, not as a result" "$(cut -f3 <<<"$OUT")" "no answer: the Spotify sign-in may have expired (spotify_player authenticate)"
eq "and nothing of it is left" "$(left 8.32)" 0
# the search answers, then leaves a helper holding the output open
cat > "$TMP/bin/spotify_player" <<'STUB'
#!/bin/sh
sleep 8.33 &
printf '%s' "$ANSWER"
STUB
start=$SECONDS
ANSWER="$GOOD" run --search song
eq "a helper left behind by an answer does not hold up the result" "$((SECONDS - start < 6))$OUT" "1$(printf 'spotify:track:t1\ttrack\tSong\tBand')"
eq "and is stopped" "$(left 8.33)" 0
# the timer itself is cleaned up after a quick answer
printf '#!/bin/sh\nprintf "%%s" "$ANSWER"\n' > "$TMP/bin/spotify_player"
ANSWER="$GOOD" SPFIND_TIMEOUT=37 run --search song
eq "no timer is left running after an answer" "$(left 37)" 0
# a search that exits 137 by itself is a failed search too
printf '#!/bin/sh\nexit 137\n' > "$TMP/bin/spotify_player"
run --search song
eq "exit 137 of its own is a failed search" "$(cut -f3 <<<"$OUT")" "the search failed; try again"

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
