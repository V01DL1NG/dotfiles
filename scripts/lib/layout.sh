#!/usr/bin/env bash
# layout.sh — the one-time repair for setups made before the repo had folders.
#
# Three local, untracked files moved into config/, and five links under $HOME
# point at files that moved. Local files are only ever renamed with mv: nothing
# here reads, prints or copies them.
#
# Must run on bash 3.2. Sourcing it does nothing.
#
# Records are "action<TAB>from<TAB>to":
#   move      a local file to move into config/
#   conflict  a local file exists at both paths; neither is touched
#   relative  a local file is a relative link, which moving would break
#   relink    from = a link under $HOME, to = its new target
#   failed    a move or re-link that did not work

_LAYOUT_LOCAL_FILES="gitconfig ssh_config statusline-config.json"
# link under $HOME | old path in the repo | new path
_LAYOUT_LINKS=".tmux.conf|tmux.conf|config/tmux.conf
.config/nvim/init.lua|init.lua|config/init.lua
.gitconfig|gitconfig|config/gitconfig
.ssh/config|ssh_config|config/ssh_config
.tmux/now-playing.sh|now-playing.sh|scripts/now-playing.sh"

_layout_present() { [ -e "$1" ] || [ -L "$1" ]; }
_layout_record() { printf '%s\t%s\t%s\n' "$1" "$2" "$3"; }

# layout_unmigrated <root> <local file name> — is it still at the old path?
layout_unmigrated() { _layout_present "$1/$2"; }

# layout_require_moved <root> <local file name> — for scripts that create that
# file: creating it now would put a new config in place of the live one
layout_require_moved() {
  layout_unmigrated "$1" "$2" || return 0
  echo "✗ $1/$2 is still at its old path. Run ./update.sh first: it moves it to config/$2." >&2
  return 1
}

_layout_relative_link() {
  [ -L "$1" ] || return 1
  case "$(readlink "$1")" in /*) return 1 ;; *) return 0 ;; esac
}

_layout_plan_local() {
  local name old new
  for name in $_LAYOUT_LOCAL_FILES; do
    old="$1/$name"; new="$1/config/$name"
    _layout_present "$old" || continue
    if _layout_present "$new"; then
      _layout_record conflict "$old" "$new"
    elif _layout_relative_link "$old"; then
      _layout_record relative "$old" "$new"
    else
      _layout_record move "$old" "$new"
    fi
  done
}

# _layout_link_is <link> <root> <old name> — a link to that file at the top of
# this repo? Folders are compared after following links, so any spelling counts.
_layout_link_is() {
  local target dir actual wanted
  [ -L "$1" ] || return 1
  target="$(readlink "$1")"
  [ "${target##*/}" = "$3" ] || return 1
  dir="$(dirname "$target")"
  case "$dir" in /*) ;; *) dir="$(dirname "$1")/$dir" ;; esac
  actual="$(cd "$dir" 2>/dev/null && pwd -P)" || return 1
  wanted="$(cd "$2" 2>/dev/null && pwd -P)" || return 1
  [ "$actual" = "$wanted" ]
}

# _layout_plan_links <root> [planned moves] — planned moves are the records of
# moves still to be made; they count as already done
_layout_plan_links() {
  local root="$1" planned="${2:-}" link old new
  while IFS='|' read -r link old new; do
    link="$HOME/$link"
    _layout_link_is "$link" "$root" "$old" || continue
    case "$planned" in
      *"$(_layout_record move "$root/$old" "$root/$new")"*) [ -e "$root/$old" ] || continue ;;
      *) _layout_present "$root/$old" && continue
         [ -e "$root/$new" ] || continue ;;
    esac
    _layout_record relink "$link" "$root/$new"
  done <<<"$_LAYOUT_LINKS"
}

# layout_plan <root> — what the repair would do, moves first; changes nothing
layout_plan() {
  local moves
  moves="$(_layout_plan_local "$1")"
  [ -z "$moves" ] || printf '%s\n' "$moves"
  _layout_plan_links "$1" "$moves"
}

# layout_apply <root> — do it, printing each action once done. Conflicts and
# relative links are passed through. Returns 1 if anything failed.
layout_apply() {
  local action from to status=0 records

  records="$(_layout_plan_local "$1")"
  while IFS=$'\t' read -r action from to; do
    case "$action" in
      '') ;;
      move)
        if ! _layout_present "$to" && mkdir -p "$1/config" && mv "$from" "$to" 2>/dev/null; then
          _layout_record move "$from" "$to"
        else
          _layout_record failed "$from" "$to"; status=1
        fi ;;
      *) _layout_record "$action" "$from" "$to" ;;
    esac
  done <<<"$records"

  # planned afresh: a file that did not move keeps its link
  records="$(_layout_plan_links "$1")"
  while IFS=$'\t' read -r action from to; do
    [ -n "$action" ] || continue
    if ln -sfn "$to" "$from" 2>/dev/null; then
      _layout_record relink "$from" "$to"
    else
      _layout_record failed "$from" "$to"; status=1
    fi
  done <<<"$records"

  return "$status"
}
