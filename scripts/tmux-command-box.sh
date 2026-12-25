#!/usr/bin/env bash
# ============================================================================
# tmux-command-box.sh — tmux command prompt in a small centred popup
#
# Bound to prefix : in tmux.conf, which opens it in a display-popup and passes
# the pane the key was pressed in. Reads one line and runs it as tmux commands,
# exactly as the built-in prompt would parse it.
#
# Usage: tmux-command-box.sh [pane_id]
#
#   Enter      run the line (several commands may be joined with ;)
#   Up / Down  previous commands
#   Esc        close without running (Ctrl-C and Ctrl-D always work too)
# ============================================================================

# tmux's PATH can put macOS's bash 3.2 ahead of Homebrew's, and Esc needs a
# newer one, so switch to it if there is one. Tried once, so it cannot loop.
if (( BASH_VERSINFO[0] < 5 )) && [ -z "${_BOX_REEXEC:-}" ]; then
  for newer in /opt/homebrew/bin/bash /usr/local/bin/bash; do
    [ -x "$newer" ] && _BOX_REEXEC=1 exec "$newer" "$0" "$@"
  done
fi

pane="${1:-}"

# History and scratch files live in a private directory, not in a shared /tmp
# where another user could pre-create or read them.
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/tmux-command-box"
HISTFILE="$STATE_DIR/history"
HISTSIZE=500
HISTCONTROL=ignoredups
umask 077
mkdir -p "$STATE_DIR" 2>/dev/null && chmod 700 "$STATE_DIR" 2>/dev/null
history -r "$HISTFILE" 2>/dev/null

# Esc closes the box. It needs readline's keyseq-timeout (bash 4.3+) so that
# arrow keys, which also start with Esc, keep working; older bash skips it.
if (( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 3) )); then
  bind 'set keyseq-timeout 30' 2>/dev/null
  bind '"\e": "\C-a\C-k\C-d"' 2>/dev/null
fi

IFS= read -e -r -p ' : ' cmd || exit 0
[ -n "$cmd" ] || exit 0

history -s -- "$cmd"
history -w "$HISTFILE" 2>/dev/null

# The line goes through a file so tmux parses it itself (quotes, ; and all)
tmp="$(mktemp "$STATE_DIR/cmd.XXXXXX")" || exit 1
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$cmd" > "$tmp"

if out="$(tmux source-file ${pane:+-t "$pane"} "$tmp" 2>&1)"; then
  if [ -n "$out" ]; then
    # Output (list-keys, show-options, …) opens in the pane's scrollable view,
    # the same place the built-in prompt shows it; q closes it. The same file
    # is reused in place (never deleted and recreated), and its path is
    # shell-quoted, with '#' doubled because run-shell expands tmux formats.
    printf '%s\n' "$out" > "$tmp"
    quoted="$(printf '%q' "$tmp")"
    quoted="${quoted//#/##}"
    trap - EXIT
    tmux run-shell ${pane:+-t "$pane"} "cat $quoted; rm -f $quoted" || rm -f "$tmp"
  fi
else
  # Keep the box open until a key is pressed, or the error would flash past
  printf ' %s' "${out#*: }"
  read -r -n 1 -s || true
  echo
fi
