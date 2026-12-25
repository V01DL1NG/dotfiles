# shellcheck shell=bash
# mmm.sh — install and update MMM_CLI (the "mmm" command), used by update.sh.
# The tool lives in its own repository; this only fetches it. Bash 3.2 is enough.
#
#   mmm_add player               follow the newest release
#   mmm_add player@v0.1.0        stay on that release
#   mmm_add player --from <dir>  run from a local copy (editable)
#   mmm_sync [check]             bring an added tool up to date

MMM_REPO="${MMM_REPO:-https://github.com/V01DL1NG/MMM_CLI}"
MMM_STATE="${MMM_STATE:-$HOME/.config/mmm/install}"   # what this machine asked for
MMM_VENV="${MMM_VENV:-$HOME/.local/share/mmm/venv}"
MMM_BIN="${MMM_BIN:-$HOME/.local/bin}"
MMM_ZSHENV="${MMM_ZSHENV:-${ZDOTDIR:-$HOME}/.zshenv}"   # read by every zsh; no theme writes it
MMM_MARK="# >>> dotfiles: tools on PATH >>>"

# git for a private repository: use gh's sign-in for this command only
mmm_git() {
  if command -v gh >/dev/null 2>&1; then
    GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1 \
      GIT_CONFIG_KEY_0=credential.https://github.com.helper \
      GIT_CONFIG_VALUE_0='!gh auth git-credential' "$@"
  else GIT_TERMINAL_PROMPT=0 "$@"; fi
}

mmm_latest() { # the newest vX.Y.Z tag; fails when there is none or no access
  local tags
  tags="$(mmm_git git ls-remote --tags --refs "$MMM_REPO" 2>/dev/null)" || return 1
  tags="$(printf '%s\n' "$tags" | sed -n 's#.*refs/tags/\(v[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)$#\1#p' \
    | sort -t. -k1.2,1n -k2,2n -k3,3n | tail -n 1)"
  [ -n "$tags" ] && echo "$tags"
}

mmm_state() { # <key>
  [ -f "$MMM_STATE" ] && sed -n "s/^$1=//p" "$MMM_STATE" | tail -n 1
}

mmm_save() { # <pin> <from> <installed>
  mkdir -p "$(dirname "$MMM_STATE")"
  printf 'pin=%s\nfrom=%s\ninstalled=%s\n' "$1" "$2" "$3" > "$MMM_STATE"
}

mmm_install() { # <tag> | --editable <dir>; uv when present, else a virtual environment
  local spec editable=""
  if [ "$1" = --editable ]; then editable=--editable; spec="$2"
  else spec="git+$MMM_REPO@$1"; fi
  if command -v uv >/dev/null 2>&1; then
    mmm_git uv tool install --force ${editable:+"$editable"} "$spec"
    return
  fi
  command -v python3 >/dev/null 2>&1 || { echo "mmm: python3 is needed" >&2; return 1; }
  [ -x "$MMM_VENV/bin/python" ] || python3 -m venv "$MMM_VENV" || return 1
  # the pip that comes with macOS is too old for this
  "$MMM_VENV/bin/python" -m pip install -q --upgrade pip || return 1
  mmm_git "$MMM_VENV/bin/python" -m pip install -q --upgrade --force-reinstall \
    ${editable:+"$editable"} "$spec" || return 1
  mkdir -p "$MMM_BIN" && ln -sfn "$MMM_VENV/bin/mmm" "$MMM_BIN/mmm"
}

# Puts the folder with "mmm" on PATH, once. The block is marked, so it can be
# found again and removed by hand.
mmm_path() {
  local dir="$MMM_BIN"
  case "$dir" in *[\"\`\\\$]*) echo "mmm: add $dir to your PATH by hand" >&2; return 0 ;; esac
  case "$dir" in "$HOME"/*) dir="\$HOME/${dir#"$HOME"/}" ;; esac
  ! grep -qxF "$MMM_MARK" "$MMM_ZSHENV" 2>/dev/null || return 0
  {
    [ ! -s "$MMM_ZSHENV" ] || echo
    echo "$MMM_MARK"
    printf 'case ":$PATH:" in *":%s:"*) ;; *) export PATH="%s:$PATH" ;; esac\n' "$dir" "$dir"
    echo "# <<< dotfiles: tools on PATH <<<"
  } >> "$MMM_ZSHENV" || { echo "mmm: could not write $MMM_ZSHENV" >&2; return 0; }
  echo "mmm: added $MMM_BIN to PATH in $MMM_ZSHENV (open a new shell)"
}

# The config in this repository, linked into place; a file of your own is kept
mmm_link_config() { # <repo root>
  local target="$HOME/.config/mmm/config.toml"
  mkdir -p "$(dirname "$target")"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    echo "mmm: $target is your own file, left as it is"
  else ln -sfn "$1/config/player.toml" "$target"; fi
}

mmm_add() { # <repo root> player[@tag] [--from <dir>]
  local root="$1" what="${2:-}" pin="" from="" tag
  case "$what" in
    player) ;;
    player@v[0-9]*) pin="${what#player@}" ;;
    *) echo "usage: update.sh add player[@vX.Y.Z] [--from <dir>]" >&2; return 1 ;;
  esac
  if [ $# -gt 2 ]; then
    [ "$3" = --from ] && [ $# -eq 4 ] && [ -z "$pin" ] && [ -f "$4/pyproject.toml" ] \
      || { echo "mmm: --from takes the folder of a copy of MMM_CLI" >&2; return 1; }
    from="$(cd "$4" && pwd)"
    mmm_install --editable "$from" || return 1
    mmm_save "" "$from" local
  else
    tag="$pin"
    [ -n "$tag" ] || tag="$(mmm_latest)" \
      || { echo "mmm: no release found at $MMM_REPO (network, or gh auth login)" >&2; return 1; }
    mmm_install "$tag" || return 1
    mmm_save "$pin" "" "$tag"
  fi
  mmm_link_config "$root"
  mmm_path
  echo "mmm is installed. Check it with: mmm doctor"
}

mmm_sync() { # [check]; does nothing where the player was never added
  local pin from have want
  [ -f "$MMM_STATE" ] || return 0
  [ "${1:-}" = check ] || mmm_path
  pin="$(mmm_state pin)"; from="$(mmm_state from)"; have="$(mmm_state installed)"
  if [ -n "$from" ]; then echo "mmm: runs from $from, not updated"; return 0; fi
  want="$pin"
  [ -n "$want" ] || want="$(mmm_latest)" \
    || { echo "mmm: could not look for a release; $have is kept"; return 1; }
  if [ "$want" = "$have" ]; then echo "mmm: $have is current"; return 0; fi
  if [ "${1:-}" = check ]; then echo "mmm: would go from $have to $want"; return 0; fi
  mmm_install "$want" || { echo "mmm: installing $want failed; run update.sh again"; return 1; }
  mmm_save "$pin" "" "$want"
  echo "mmm: updated from $have to $want"
}
