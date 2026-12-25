# shellcheck shell=bash
# scripts/lib/backup.sh — where a backup of a file goes. Source this; do not run.
#
# iTerm2 loads the files in DynamicProfiles/, backups included, and a backup
# repeats the live profile's GUIDs. Those backups are kept elsewhere.
# profile.sh repeats this rule inside exported containers and in rollback.

# backup_path <target> <timestamp> — print an unused backup path, create its dir
backup_path() {
  local target="$1" ts="$2" dir base candidate n=0
  dir="$(dirname "$target")"
  if [ "$(basename "$dir")" = "DynamicProfiles" ]; then
    dir="$HOME/.dotfiles-backups/iterm2-dynamic-profiles"
  fi
  mkdir -p "$dir"
  base="$dir/$(basename "$target").backup.$ts"
  candidate="$base"
  while [ -e "$candidate" ] || [ -L "$candidate" ]; do
    n=$((n + 1))
    candidate="$base.$n"
  done
  printf '%s\n' "$candidate"
}
