#!/usr/bin/env bash
# now-playing.sh — what is playing, for the tmux status bar
#
# Usage:
#   now-playing.sh    print the track (nothing when all is paused)
#
# Controls are in the media player, mmm.
#
# A SoundCloud tab that macOS reports as playing wins: both can play at once, and
# Spotify then says "playing" too. Otherwise Spotify and Music are asked directly,
# because macOS can go on naming a *paused* browser as the media source while
# Spotify plays (it never names Spotify itself).
#
# Titles come from web pages and track files, so treat them as untrusted: they
# reach AppleScript only as arguments, and tmux only with # doubled.

APP=""    # bundle id of what is playing
LABEL=""  # what the bar says
SC=0      # 1 when system_source found a SoundCloud tab that is playing

app_track() { # <Spotify|Music>
  osascript -e "application \"$1\" is running" 2>/dev/null | grep -q true || return 1
  LABEL="$(osascript -e "tell application \"$1\" to if player state is playing then artist of current track & \" - \" & name of current track" 2>/dev/null)"
  [ -n "$LABEL" ]
}

# soundcloud_tab <browser> <track title>
# Prints the title of the SoundCloud tab that holds the track. Needs no "JavaScript from Apple Events" setting.
soundcloud_tab() {
  local name_of
  case "$1" in
    Safari) name_of="name of t" ;;
    *)      name_of="title of t" ;;
  esac
  osascript - "$2" 2>/dev/null <<APPLESCRIPT
on run argv
  set trackTitle to item 1 of argv
  tell application "$1"
    repeat with w in windows
      repeat with t in tabs of w
        if URL of t starts with "https://soundcloud.com/" then
          set tabName to $name_of
          if tabName contains trackTitle then
            return tabName
          end if
        end if
      end repeat
    end repeat
  end tell
  return ""
end run
APPLESCRIPT
}

# Sets APP and LABEL from the media source macOS reports, if it is playing
system_source() {
  local source rate title answer browser="" tab=""
  command -v nowplaying-cli >/dev/null 2>&1 || return 1
  answer="$(nowplaying-cli get playbackRate title 2>/dev/null)"
  rate="${answer%%$'\n'*}"
  case "$rate" in ''|null|0|0.0) return 1 ;; esac
  source="$(nowplaying-cli get-raw 2>/dev/null \
    | sed -n 's/.*ClientBundleIdentifier" *: *"\([A-Za-z0-9._-]*\)".*/\1/p' | head -n 1)"
  [ -n "$source" ] || return 1
  title=""
  case "$answer" in *$'\n'*) title="${answer#*$'\n'}" ;; esac
  [ "$title" != null ] || title=""

  case "$source" in
    com.brave.Browser*)                    source=com.brave.Browser; browser="Brave Browser" ;;
    com.google.Chrome*)                    source=com.google.Chrome; browser="Google Chrome" ;;
    com.microsoft.edgemac*)                source=com.microsoft.edgemac; browser="Microsoft Edge" ;;
    com.apple.Safari*|com.apple.WebKit.*)  source=com.apple.Safari; browser="Safari" ;;
    org.mozilla.*)                         browser="Firefox" ;;
    *)                                     APP="$source"; LABEL="$title"; return 0 ;;
  esac
  APP="$source"

  # A browser's title is shown only when a SoundCloud tab holds it, so other
  # pages never reach the bar. Firefox offers no way to look at its tabs.
  [ "$browser" != Firefox ] && [ -n "$title" ] || return 0
  tab="$(soundcloud_tab "$browser" "$title")"
  LABEL="${tab%% | *}"
  [ -z "$LABEL" ] || SC=1
}

system_source
if [ "$SC" -ne 1 ]; then
  # not a confirmed SoundCloud: ask the apps, and use what macOS said only after them
  sys_app="$APP"; sys_label="$LABEL"; APP=""; LABEL=""
  app_track Spotify && APP=com.spotify.client
  [ -n "$APP" ] || { app_track Music && APP=com.apple.Music; }
  [ -n "$APP" ] || { APP="$sys_app"; LABEL="$sys_label"; }
fi

if [ -n "$LABEL" ]; then
  printf '%s\n' "$LABEL" | cut -c1-50 | sed 's/#/##/g'
fi
exit 0
