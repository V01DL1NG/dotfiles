#!/usr/bin/env bash
# spotify-config.sh — set up spotify_player, which the media player (mmm) and
# "sp find" work through. Needs Spotify Premium. Safe to run again: finished steps are skipped.
#
# Usage:
#   ./setup/spotify-config.sh            # install and sign in
#   ./setup/spotify-config.sh --status   # show what is set up, change nothing
set -euo pipefail
umask 077   # the sign-in files are for you alone

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=scripts/lib/platform.sh
. "$REPO_ROOT/scripts/lib/platform.sh"

CACHE="$HOME/.cache/spotify-player"
# 0.25.2 sends its search sign-in to an address Spotify rejects:
# https://github.com/aome510/spotify-player/issues/1114
BROKEN_VERSION=0.25.2
FIX_URI="http://127.0.0.1:8989/ncspot_login"
WAIT_SECONDS=300

die() { echo "spotify-config: $1" >&2; exit 1; }

signed_in_search()   { local f; for f in "$CACHE"/*_token.json; do [ -s "$f" ] && return 0; done; return 1; }
signed_in_playback() { [ -s "$CACHE/credentials.json" ]; }

spotify_app()     { [ -d /Applications/Spotify.app ] || [ -d "$HOME/Applications/Spotify.app" ]; }

protect() {
  mkdir -p "$CACHE"
  chmod 700 "$CACHE"
  find "$CACHE" -maxdepth 1 -type f -name '*.json' -exec chmod 600 {} +
}

status() {
  local state
  if command -v spotify_player >/dev/null 2>&1; then spotify_player --version
  else echo "spotify_player: not installed"; fi
  state=no; ! signed_in_search || state=yes;   echo "signed in for search and library: $state"
  state=no; ! signed_in_playback || state=yes; echo "signed in for playback: $state"
  state=no; ! command -v jq >/dev/null 2>&1 || state=yes; echo "jq: $state"
  state=no; ! spotify_app || state=yes;        echo "Spotify app: $state"
}

# The sign-in command goes on to a second page that cannot work with the
# workaround, so it is stopped as soon as the first sign-in is saved
sign_in_search_workaround() {
  local pid waited=0
  echo ""
  echo "Step 1 of 2: approve the page in your browser."
  echo "This version may then open a second page saying 'redirect_uri: Not matching"
  echo "configuration'. That is expected: close that tab."
  spotify_player -o ap_port=443 -o "login_redirect_uri=$FIX_URI" authenticate &
  pid=$!
  # a background command does not get Ctrl+C by itself
  trap 'kill "$pid" 2>/dev/null; exit 130' INT TERM HUP
  while ! signed_in_search; do
    kill -0 "$pid" 2>/dev/null || break
    [ "$waited" -lt $((WAIT_SECONDS * 2)) ] || break
    sleep 0.5; waited=$((waited + 1))
  done
  sleep 1
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  trap - INT TERM HUP
  signed_in_search || die "the first sign-in did not finish; run this again"
}

case "${1:-}" in
  '') ;;
  --status) status; exit 0 ;;
  *) die "usage: spotify-config.sh [--status]" ;;
esac

[ "$DOTFILES_OS" = macos ] || die "this setup is for macOS"
if ! command -v spotify_player >/dev/null 2>&1; then
  command -v brew >/dev/null 2>&1 || die "Homebrew is needed: https://brew.sh"
  brew install spotify_player
  command -v spotify_player >/dev/null 2>&1 || die "spotify_player did not install"
fi
version="$(spotify_player --version | awk '{print $2}')"

# searching needs jq; installing it needs no sign-in
if ! command -v jq >/dev/null 2>&1; then
  command -v brew >/dev/null 2>&1 || die "Homebrew is needed to install jq: https://brew.sh"
  brew install jq
fi
spotify_app \
  || echo "Note: the Spotify app was not found. Install it: brew install --cask spotify"

protect
if signed_in_search && signed_in_playback; then
  echo "spotify_player $version is set up. In tmux: prefix P."
  exit 0
fi

[ -t 0 ] || [ -n "${SPOTIFY_CONFIG_NO_TTY_CHECK:-}" ] || die "run this in a terminal: it needs you to sign in"
cat <<'TXT'
spotify_player is a third-party app. Signing in lets it control playback, read
your private playlists and listening history, and change your playlists, library
and follows. The approval pages name Spotify and "ncspot", not spotify_player.
Enter your password only on https://accounts.spotify.com (or your usual sign-in
provider), and stop if a page asks for payment or password changes.
TXT
printf 'Continue? [y/N] '
read -r answer || answer=""
case "$answer" in y|Y|yes) ;; *) die "stopped; nobody was signed in" ;; esac

if ! signed_in_search; then
  if [ "$version" = "$BROKEN_VERSION" ]; then
    sign_in_search_workaround
  else
    spotify_player -o ap_port=443 authenticate || die "the sign-in did not finish; run this again"
    protect
  fi
fi

if ! signed_in_playback; then
  echo ""
  echo "Step 2 of 2: approve the page if asked. When the player opens, press q."
  spotify_player -o ap_port=443 -o enable_streaming=Never || die "the sign-in did not finish; run this again"
fi

protect
signed_in_search && signed_in_playback || die "a sign-in is still missing; run this again"
echo ""
echo "Done. Keep the Spotify app open, then in tmux: prefix P."
