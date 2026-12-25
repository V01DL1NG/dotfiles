# shellcheck shell=bash
# scripts/lib/container.sh — read a profile container as data. Source this.
#
# A container is also a shell script, and it may come from anyone. Nothing here
# runs, sources or evaluates any part of it: lines are only matched as text.
# Must run on bash 3.2.

# container_clean — strip control characters (all but tab and new line), so
# text from a container cannot drive the terminal or hide what it says. That
# includes the UTF-8 forms of the second control set and of the characters that
# reverse the direction of text.
container_clean() {
  LC_ALL=C tr -d '\000-\010\013-\037\177' |
    LC_ALL=C sed -e $'s/\xc2[\x80-\x9f]//g' \
      -e $'s/\xe2\x80[\xaa-\xae]//g' -e $'s/\xe2\x81[\xa6-\xa9]//g'
}

# container_header <file> <key> — a "# Key: value" line above the first empty line
container_header() {
  awk -v key="# $2:" '
    /^$/ { exit }
    index($0, key) == 1 { v = substr($0, length(key) + 1); sub(/^[ \t]*/, "", v); print v; exit }
  ' "$1" | container_clean
}

# container_entries <file> — the quoted lines of the one _FILES list, without
# their quotes. Fails unless there is exactly one finished list of such lines.
container_entries() {
  awk -v q="'" '
    /^_FILES=\($/ { if (seen++) bad = 1; open = 1; next }
    open && /^\)$/ { open = 0; next }
    open {
      line = $0
      sub(/^[ \t]*/, "", line)
      n = length(line)
      if (n < 2 || substr(line, 1, 1) != q || substr(line, n, 1) != q) { bad = 1; next }
      line = substr(line, 2, n - 2)
      if (index(line, q)) { bad = 1; next }
      out[++count] = line
    }
    END {
      if (!seen || open || bad) exit 1
      for (i = 1; i <= count; i++) print out[i]
    }
  ' "$1"
}

# _container_name <name> — a plain file name: ordinary ASCII only (so no folder,
# no backslash and nothing hidden, whatever the locale), not starting with a
# dot, and short enough to leave room for a backup suffix
_container_name() {
  local LC_ALL=C
  local allowed='A-Za-z0-9._ ()+@,=-'
  [ "${#1}" -le 100 ] || return 1
  case "$1" in
    ''|.*) return 1 ;;
    *[!$allowed]*) return 1 ;;
  esac
}

# _container_decode — base64 on stdin; older macOS only knows -D
_container_decode() {
  case "$(uname -s)" in
    Darwin) base64 -D ;;
    *)      base64 -d ;;
  esac
}

# container_dest <destination as written> — print the real path, if it is one of
# the files a profile installs. "$HOME" is replaced as text, never evaluated.
container_dest() {
  local rel name
  case "$1" in
    '$HOME/'*) rel="${1#'$HOME/'}" ;;
    *) return 1 ;;
  esac
  case "$rel" in
    .zshrc|.p10k.zsh|.tmux.theme.conf|.config/dotfiles/theme.lua|.config/ghostty/config|.config/kitty/kitty.conf) ;;
    oh-my-posh/*)
      name="${rel#oh-my-posh/}"
      _container_name "$name" || return 1
      case "$name" in *.json|*.yaml|*.yml|*.toml) ;; *) return 1 ;; esac ;;
    'Library/Application Support/iTerm2/DynamicProfiles/'*)
      name="${rel#'Library/Application Support/iTerm2/DynamicProfiles/'}"
      _container_name "$name" || return 1
      case "$name" in *.json) ;; *) return 1 ;; esac ;;
    *) return 1 ;;
  esac
  printf '%s\n' "$HOME/$rel"
}

_container_refuse() { printf '✗ %s\n' "$1" | container_clean >&2; return 1; }

# container_load <file> <empty folder> — check the whole container, and only
# then say what it holds: one "decoded file<TAB>destination" line per entry.
# Any problem refuses all of it.
container_load() {
  local entries entry expr data dest base n=0 list="" seen="
" names="
"
  entries="$(container_entries "$1")" ||
    { _container_refuse "$1: not a profile container (no readable file list)"; return 1; }
  while IFS= read -r entry; do
    [ -n "$entry" ] || continue
    n=$((n + 1))
    case "$entry" in
      *'|'*) expr="${entry%%|*}"; data="${entry#*|}" ;;
      *) _container_refuse "entry without content: $entry"; return 1 ;;
    esac
    dest="$(container_dest "$expr")" ||
      { _container_refuse "it would write somewhere profiles do not: $expr"; return 1; }
    case "$seen" in
      *"
$dest
"*) _container_refuse "the same file twice: $expr"; return 1 ;;
    esac
    seen="$seen$dest
"
    # two files with one name (in other folders, or differing only in case, which the
    # Mac treats as the same file) would be mixed up when compared; refuse them
    base="$(printf '%s' "${dest##*/}" | tr '[:upper:]' '[:lower:]')"
    case "$names" in
      *"
$base
"*) _container_refuse "two files with the same name: ${dest##*/}"; return 1 ;;
    esac
    names="$names$base
"
    case "$data" in
      *[!A-Za-z0-9+/=]*) _container_refuse "unreadable content for: $expr"; return 1 ;;
    esac
    printf '%s' "$data" | _container_decode > "$2/$n" 2>/dev/null ||
      { _container_refuse "unreadable content for: $expr"; return 1; }
    list="$list$2/$n	$dest
"
  done <<EOT
$entries
EOT
  [ -n "$list" ] || { _container_refuse "$1: it holds no files"; return 1; }
  printf '%s' "$list"
}
