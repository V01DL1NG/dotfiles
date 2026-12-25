#!/usr/bin/env bash
# sp-find.sh — pick something from Spotify in fzf, then play it or copy its link
# (run it as "sp find")
#
# Your library is read from spotify_player's cache, without the network. A
# search of all of Spotify goes through spotify_player and its sign-in.
# Playback goes through sp.sh. Bash 3.2 is enough.
set -uo pipefail

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
SP="${SELF%/*}/sp.sh"
CACHE="$HOME/.cache/spotify-player"

die() { echo "sp find: $1" >&2; exit 1; }

# One row per item: URI <tab> kind <tab> name <tab> detail
# Names come from other people: control characters are removed, so they cannot
# send codes to the terminal or forge a column or a row.
JQ_ROWS='
  def clean: (. // "" | tostring | gsub("[\u0000-\u001f\u007f-\u009f]"; " "));
  def who: [.artists[]?.name] | join(", ");
  def row($kind; $detail):
    select((.id // "") | test("^[A-Za-z0-9]+$"))
    | ["spotify:\($kind):\(.id)", $kind, (.name | clean), ($detail | clean)] | @tsv;
'

rows() { # <file> <jq filter>; a missing or broken file gives nothing
  [ -f "$1" ] || return 0
  jq -r "$JQ_ROWS $2" "$1" 2>/dev/null || true
}

library() {
  rows "$CACHE/SavedTracks_cache.json" '.[] | row("track"; who)'
  rows "$CACHE/SavedAlbums_cache.json" '.[] | row("album"; who)'
  rows "$CACHE/Playlists_cache.json" '.[] | .Playlist // empty | row("playlist"; .owner[0])'
  rows "$CACHE/FollowedArtists_cache.json" '.[] | row("artist"; "")'
  rows "$CACHE/SavedShows_cache.json" '.[] | row("show"; "")'
}

# Without a sign-in spotify_player would start one in the browser, so check first
signed_in() {
  local f
  [ -f "$CACHE/credentials.json" ] || return 1
  for f in "$CACHE"/*_token.json; do [ -s "$f" ] && return 0; done
  return 1
}

# Runs a command, and stops it after <seconds> (macOS has no timeout command). It
# returns 124 then. A value that is not a positive whole number means 15, because
# `sleep` would fail at once and the command would be stopped at once.
#
# The command runs as its own process group, so stopping it also stops anything it
# started (a helper that kept the output open would make the caller of $(...) wait for
# it). It is asked to end (SIGTERM) and, if it ignores that, forced after 2 seconds. A
# helper it leaves behind after it answers is stopped too. The watcher must not hold
# the output open either, and cleans up its own timer. It leaves a flag file before it
# stops the command, so a command that ends with 143 or 137 by itself is not taken
# for a timeout.
with_timeout() { # <seconds> <command...>
  local secs="$1" pid watcher rc flag monitor=""
  shift
  case "$secs" in ''|*[!0-9]*|0|0[0-9]*) secs=15 ;; esac
  flag="$(mktemp 2>/dev/null)" && rm -f "$flag" || flag=""
  case $- in *m*) monitor=1 ;; esac
  set -m   # a background command then gets a process group of its own: -$pid
  "$@" </dev/null & pid=$!
  [ -n "$monitor" ] || set +m
  (
    trap 'kill "$t" 2>/dev/null; exit 0' TERM
    sleep "$secs" & t=$!; wait "$t"
    [ -z "$flag" ] || : > "$flag"
    kill -TERM -- "-$pid" 2>/dev/null
    sleep 2 & t=$!; wait "$t"
    kill -KILL -- "-$pid" 2>/dev/null
  ) >/dev/null 2>&1 & watcher=$!
  wait "$pid" 2>/dev/null; rc=$?
  kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null
  kill -TERM -- "-$pid" 2>/dev/null   # anything it left behind
  # 143 is SIGTERM and 137 SIGKILL: the watcher's, if it left its flag; without a
  # flag file to tell, they count as the watcher's, as they did before
  if { [ "$rc" -eq 143 ] || [ "$rc" -eq 137 ]; } && { [ -z "$flag" ] || [ -e "$flag" ]; }; then
    rc=124
  fi
  [ -z "$flag" ] || rm -f "$flag"
  return "$rc"
}

# A row without a URI is a message: it can be read, but not played
message() { printf '\t!\t%s\t\n' "$1"; }

search() { # <query>
  local out found
  case "$1" in *[![:space:]]*) ;; *) message "type something first, then press ctrl-s"; return 0 ;; esac
  command -v spotify_player >/dev/null 2>&1 && signed_in \
    || { message "sign in first: run setup/spotify-config.sh"; return 0; }
  out="$(with_timeout "${SPFIND_TIMEOUT:-15}" \
    spotify_player -o enable_streaming=Never -o ap_port=443 search -- "$1" 2>/dev/null)"
  case $? in
    0) ;;
    124) message "no answer: the Spotify sign-in may have expired (spotify_player authenticate)"; return 0 ;;
    *) message "the search failed; try again"; return 0 ;;
  esac
  found="$(jq -r "$JQ_ROWS"'
    (.tracks[]?    | row("track"; who)),
    (.artists[]?   | row("artist"; "")),
    (.albums[]?    | row("album"; who)),
    (.playlists[]? | row("playlist"; .owner[0])),
    (.shows[]?     | row("show"; "")),
    (.episodes[]?  | row("episode"; .show.name))' <<<"$out" 2>/dev/null)" \
    || { message "the answer could not be read"; return 0; }
  if [ -n "$found" ]; then printf '%s\n' "$found"; else message "nothing found"; fi
}

pick() {
  local out key row uri rest
  command -v fzf >/dev/null 2>&1 || die "this needs fzf (brew install fzf)"
  command -v jq >/dev/null 2>&1 || die "this needs jq (brew install jq)"
  # the list starts as your library, filtered as you type. After ctrl-s it holds
  # Spotify's own answer, so the query is cleared to show all of it.
  out="$(library | SPFIND="$SELF" SHELL=/bin/sh fzf \
    --delimiter='\t' --with-nth=2.. --tabstop=10 --no-multi --layout=reverse \
    --query="${1:-}" --prompt='library> ' --expect=ctrl-y \
    --header='enter play · ctrl-y copy link · ctrl-s search all of Spotify · ctrl-l library' \
    --bind='ctrl-s:change-prompt(spotify> )+reload(bash "$SPFIND" --search {q})+clear-query' \
    --bind='ctrl-l:change-prompt(library> )+reload(bash "$SPFIND" --library)+clear-query')" \
    || return 0   # closed without choosing
  { IFS= read -r key; IFS= read -r row; } <<<"$out"
  uri="${row%%$'\t'*}"
  [ -n "$uri" ] || return 0
  if [ "$key" = ctrl-y ]; then
    rest="${uri#spotify:}"
    printf 'https://open.spotify.com/%s/%s' "${rest%%:*}" "${rest#*:}" | pbcopy || die "could not copy"
    echo "link copied"
  else
    bash "$SP" play "$uri"
  fi
}

case "${1:-}" in
  --library) library ;;
  --search)  search "${2:-}" ;;
  *) pick "$*" ;;
esac
