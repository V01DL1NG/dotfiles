#!/usr/bin/env bash
# ============================================================================
# update.sh — non-destructive dotfiles update
#
# Pulls the latest repo changes and re-applies the installed profile.
# Skips files the user has personally modified; prompts on conflicts.
#
# Usage:
#   ./update.sh          # pull + smart re-apply
#   ./update.sh --check  # show what would change, no writes
#   ./update.sh add player[@vX.Y.Z] [--from <dir>]   # add the media player (mmm)
#
# The one thing it installs is a tool you added yourself, at its newest release.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_FILE="$HOME/.config/dotfiles/state"
CHECK_ONLY=false
# shellcheck source=scripts/lib/backup.sh
. "$SCRIPT_DIR/scripts/lib/backup.sh"
# shellcheck source=scripts/lib/zshrc-roles.sh
. "$SCRIPT_DIR/scripts/lib/zshrc-roles.sh"
# shellcheck source=scripts/lib/themes.sh
. "$SCRIPT_DIR/scripts/lib/themes.sh"
# shellcheck source=scripts/lib/layout.sh
. "$SCRIPT_DIR/scripts/lib/layout.sh"
# shellcheck source=scripts/lib/mmm.sh
. "$SCRIPT_DIR/scripts/lib/mmm.sh"

if [ "${1:-}" = add ]; then
  mmm_add "$SCRIPT_DIR" "${@:2}"
  exit
fi

# ── Colors ───────────────────────────────────────────────────────────────────
BOLD='\033[1m'
PURPLE='\033[38;2;105;48;122m'
LAVENDER='\033[38;2;239;220;249m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
RESET='\033[0m'

info()    { echo -e "  ${LAVENDER}${1}${RESET}"; }
success() { echo -e "  ${GREEN}✓${RESET}  ${1}"; }
warn()    { echo -e "  ${YELLOW}!${RESET}  ${1}"; }
error()   { echo -e "  ${RED}✗${RESET}  ${1}" >&2; }
header()  { echo -e "\n${BOLD}${PURPLE}${1}${RESET}"; }

# ── Parse args ────────────────────────────────────────────────────────────────
for arg in "$@"; do
  case "$arg" in
    --check|-n) CHECK_ONLY=true ;;
    -h|--help)
      echo ""
      echo -e "${BOLD}update.sh${RESET} — non-destructive dotfiles update"
      echo ""
      echo "  Usage:"
      echo "    ./update.sh          pull latest + smart re-apply"
      echo "    ./update.sh --check  preview what would change (no writes)"
      echo "    ./update.sh add player[@vX.Y.Z] [--from <dir>]   add the media player"
      echo ""
      exit 0
      ;;
    *) error "Unknown option: $arg"; exit 1 ;;
  esac
done

# ── Read state file ───────────────────────────────────────────────────────────
read_state() {
  local key="$1"
  if [ ! -f "$STATE_FILE" ]; then
    echo ""
    return
  fi
  # a missing key is normal; without "|| true", set -e would end the script
  grep "^${key}=" "$STATE_FILE" 2>/dev/null | head -1 | cut -d= -f2- || true
}

# ── Hash helpers ──────────────────────────────────────────────────────────────
hash_file() {
  local path="$1"
  [ -f "$path" ] || { echo "missing"; return; }
  shasum -a 256 "$path" | awk '{print "sha256:"$1}'
}

# ── Pull latest changes ───────────────────────────────────────────────────────
header "Updating dotfiles repo"

# Take a pre-update snapshot for incident recovery / diffing
if ! $CHECK_ONLY && [ -f "$SCRIPT_DIR/scripts/snapshot.sh" ]; then
  bash "$SCRIPT_DIR/scripts/snapshot.sh" >/dev/null 2>&1 && \
    info "pre-update snapshot saved to ~/.dotfiles-snapshots/" || true
fi

if ! git -C "$SCRIPT_DIR" diff --quiet HEAD 2>/dev/null; then
  warn "Uncommitted changes in repo — skipping pull"
else
  if $CHECK_ONLY; then
    info "  [check mode] would run: git pull --rebase"
  else
    head_before="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
    git -C "$SCRIPT_DIR" pull --rebase
    success "repo updated"
    # bash is still reading the old script: restart so the pulled code runs
    if [ -z "${DOTFILES_UPDATE_RESTARTED:-}" ] && \
       [ "$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)" != "$head_before" ]; then
      DOTFILES_UPDATE_RESTARTED=1 exec bash "$SCRIPT_DIR/update.sh" "$@"
    fi
  fi
fi

# ── Tools added with "update.sh add" ──────────────────────────────────────────
if $CHECK_ONLY; then mmm_sync check || true
else mmm_sync || warn "the media player was not updated"; fi

# ── Repair a setup made before the repo had folders ───────────────────────────
# Runs after the pull, and with or without an installed profile
repair_layout() {
  local records action from to
  if $CHECK_ONLY; then
    records="$(layout_plan "$SCRIPT_DIR")"
  else
    records="$(layout_apply "$SCRIPT_DIR")" || true
  fi
  [ -n "$records" ] || return 0
  header "Moving to the new folder layout"
  while IFS=$'\t' read -r action from to; do
    case "$action" in
      move)
        if $CHECK_ONLY; then info "  [check mode] would move $from → $to"
        else success "moved $from → $to"; fi ;;
      relink)
        if $CHECK_ONLY; then info "  [check mode] would re-link $from → $to"
        else success "re-linked $from → $to"; fi ;;
      conflict)
        warn "Both $from and $to exist, so neither was touched."
        warn "  To finish: merge $from into $to, remove $from, then run ./update.sh again" ;;
      relative)
        warn "$from is a relative link, so it was left where it is."
        warn "  To finish: make $to lead to your file, remove $from, then run ./update.sh again" ;;
      failed) warn "could not change $from → $to — fix the cause, then run ./update.sh again" ;;
    esac
  done <<<"$records"
}
repair_layout

# ── Determine installed profile ───────────────────────────────────────────────
THEME="$(theme_current "$STATE_FILE")"

if [ -z "$THEME" ]; then
  warn "No installed theme recorded in $STATE_FILE"
  warn "Run ./choose-profile.sh to install one first"
  exit 0
fi

OLD_PROFILE="$(read_state profile)"
if [ -n "$OLD_PROFILE" ] && [ -z "$(read_state theme)" ]; then
  info "moving $OLD_PROFILE → $THEME"
fi
info "Installed theme: ${BOLD}$THEME${RESET}"

COLOUR="${THEME% *}"; STYLE="${THEME#* }"
if ! theme_colour_exists "$SCRIPT_DIR" "$COLOUR" || ! theme_style_exists "$SCRIPT_DIR" "$STYLE"; then
  error "Theme not found: colour set '$COLOUR', style '$STYLE'"
  error "Pick another with ./choose-profile.sh. Nothing was changed."
  exit 1
fi

# ── Build the file mapping for this theme ─────────────────────────────────────
# The installer's file list, built fresh to compare against.
# Each entry: "source_path|dest_path|label"
GEN_DIR="$(mktemp -d)"
trap 'rm -rf "$GEN_DIR"' EXIT
if ! files="$(theme_files "$SCRIPT_DIR" "$COLOUR" "$STYLE" "$GEN_DIR")"; then
  error "Nothing was changed."
  exit 1
fi

declare -a FILE_MAP=()
while IFS='|' read -r kind src rel label; do
  profile_wants "$kind" || continue
  FILE_MAP+=( "$src|$HOME/$rel|$label" )
done <<< "$files"

# Apart from added tools, this script installs no software. A new prompt engine that is missing would
# leave every new shell broken, so stop before anything changes.
if [ "$(theme_style_get "$SCRIPT_DIR" "$STYLE" engine)" = oh-my-posh ] &&
   ! command -v oh-my-posh >/dev/null 2>&1; then
  error "oh-my-posh is not installed, and the '$STYLE' style needs it"
  error "Run ./choose-profile.sh $COLOUR $STYLE (it installs it), or install it and run ./update.sh again"
  if ! $CHECK_ONLY; then
    error "Your theme files were not changed."
    exit 1
  fi
fi

# ── Per-file update logic ─────────────────────────────────────────────────────
header "Checking files"
echo ""

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
updated=0
skipped=0
conflicts=0

# New state: for each destination, the hash of the repo content last applied to
# it. A kept file keeps its previous baseline, so it never looks untouched.
declare -a STATE_LINES=()
record() { [ -z "$2" ] || STATE_LINES+=("$1=$2"); }

# Replace a symlinked destination instead of writing through it into its target
write_dst() {
  local role_blocks=""
  if [ "$2" = "$HOME/.zshrc" ]; then
    role_blocks="$(extract_role_blocks "$2")" || true
  fi
  if [ -L "$2" ]; then
    local kept; kept="$(backup_path "$2" "$TIMESTAMP")"
    mv "$2" "$kept"
    warn "replaced symlink (kept as $kept)"
  fi
  mkdir -p "$(dirname "$2")"
  cp "$1" "$2"
  if [ -n "$role_blocks" ]; then
    printf '%s\n' "$role_blocks" >> "$2"
  fi
}

# ── Links left by the old install layout ─────────────────────────────────────
links_into_repo() {
  [ -L "$1" ] || return 1
  case "$(readlink "$1")" in "$SCRIPT_DIR"/*) return 0 ;; *) return 1 ;; esac
}

# Turn a link into the repo into a local file with the same content. A dead link
# is moved away, so the file is installed fresh.
unlink_repo_link() {
  links_into_repo "$1" || return 0
  if $CHECK_ONLY; then
    info "  [check mode] would replace the link into the repo: $1"
    return 0
  fi
  local kept copy_dir=""
  if [ -f "$1" ]; then
    copy_dir="$(mktemp -d)"
    cp "$1" "$copy_dir/content"
  fi
  kept="$(backup_path "$1" "$TIMESTAMP")"
  mv "$1" "$kept"
  if [ -n "$copy_dir" ]; then
    mv "$copy_dir/content" "$1"
    rmdir "$copy_dir"
  fi
  warn "replaced link into the repo: $1 (old link: $kept)"
}

# The old layout also linked an iTerm2 profile
for link in "$HOME/Library/Application Support/iTerm2/DynamicProfiles"/*.json; do
  unlink_repo_link "$link"
done

for entry in "${FILE_MAP[@]}"; do
  src="${entry%%|*}"
  rest="${entry#*|}"
  dst="${rest%%|*}"
  label="${rest#*|}"

  unlink_repo_link "$dst"

  # Hashes
  repo_hash="$(hash_file "$src")"
  current_hash="$(hash_file "$dst")"
  stored_hash="$(read_state "$dst")"

  # No repo file — skip
  if [ "$repo_hash" = "missing" ]; then
    warn "$label — not in repo, skipping"
    continue
  fi

  # File not installed yet — just copy
  if [ "$current_hash" = "missing" ]; then
    if $CHECK_ONLY; then
      info "$label — not installed, would copy from repo"
    else
      write_dst "$src" "$dst"
      record "$dst" "$repo_hash"
      success "$label — installed (new)"
      (( updated++ )) || true
    fi
    continue
  fi

  # Already up to date
  if [ "$current_hash" = "$repo_hash" ]; then
    record "$dst" "$repo_hash"
    success "$label — already up to date"
    continue
  fi

  # Determine state
  untouched=false
  if [ -n "$stored_hash" ] && [ "$current_hash" = "$stored_hash" ]; then untouched=true; fi

  if $untouched; then
    # User hasn't touched it, repo has changed → auto-update
    if $CHECK_ONLY; then
      info "$label — repo updated, would apply automatically"
    else
      write_dst "$src" "$dst"
      record "$dst" "$repo_hash"
      success "$label — updated from repo"
      (( updated++ )) || true
    fi

  elif [ -n "$stored_hash" ] && [ "$repo_hash" = "$stored_hash" ]; then
    # User modified, repo unchanged → keep user's version
    record "$dst" "$stored_hash"
    warn "$label — you have local edits, repo unchanged — keeping yours"
    (( skipped++ )) || true

  else
    # Both user and repo changed → conflict
    (( conflicts++ )) || true
    echo ""
    if [ -n "$stored_hash" ]; then
      warn "$label — CONFLICT: both you and the repo changed this file"
    else
      warn "$label — CONFLICT: it differs from the repo, and there is no record of the installed version"
    fi
    echo ""
    diff --color=always -u "$dst" "$src" || true
    echo ""
    if $CHECK_ONLY; then
      warn "  [check mode] would prompt: overwrite with repo version? [y/N]"
    else
      read -r -p "  Overwrite with repo version? [y/N] " choice || choice=""
      case "$choice" in
        y|Y)
          bak="$(backup_path "$dst" "$TIMESTAMP")"
          cp "$dst" "$bak"
          warn "backed up → $bak"
          write_dst "$src" "$dst"
          record "$dst" "$repo_hash"
          success "$label — updated (your backup is safe)"
          (( updated++ )) || true
          ;;
        *)
          record "$dst" "$stored_hash"
          warn "$label — kept your version"
          (( skipped++ )) || true
          ;;
      esac
    fi
  fi
done

# The new iTerm2 profile replaces the old ones, once it is in place
if ! $CHECK_ONLY; then
  while IFS='|' read -r old kept; do
    [ -n "$old" ] || continue
    warn "moved the old $(basename "$old") → $kept"
    info "set 'Dotfiles' as the default profile in iTerm2"
  done <<< "$(theme_retire_old_iterm "$TIMESTAMP")"
fi

# ── Write updated state ───────────────────────────────────────────────────────
if ! $CHECK_ONLY; then
  mkdir -p "$(dirname "$STATE_FILE")"
  {
    echo "theme=$THEME"
    echo "timestamp=$(date -u +%Y-%m-%dT%H:%M:%S)"
    for line in ${STATE_LINES[@]+"${STATE_LINES[@]}"}; do echo "$line"; done
  } > "$STATE_FILE"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
if $CHECK_ONLY; then
  header "Check complete (no changes made)"
else
  header "Update complete"
fi
echo ""
[ "$updated"   -gt 0 ] && success "$updated file(s) updated"
[ "$skipped"   -gt 0 ] && warn    "$skipped file(s) skipped (local edits preserved)"
[ "$conflicts" -gt 0 ] && warn    "$conflicts conflict(s) resolved"
echo ""
