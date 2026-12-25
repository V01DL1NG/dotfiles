# Backlog

## Media: SoundCloud and Spotify at the same time

**Done:** a SoundCloud tab that macOS reports as playing (rate above 0, title found in a
SoundCloud tab) now wins over Spotify and Music in the status bar. Probed on 2026-12-25 with
both playing in Brave: macOS named the browser with rate 1, and never named Spotify.

**Known limits:**
- SoundCloud wins even when Spotify was started later. Following the one that started last
  needs more state; do it only if it matters in practice.
- Firefox tabs cannot be read, so Firefox never wins over Spotify.
- Which source `mmm` opens on a click is decided in MMM_CLI, not here.
