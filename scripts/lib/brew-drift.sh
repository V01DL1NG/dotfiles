#!/usr/bin/env bash
# brew-drift.sh — what differs between the Brewfile and what Homebrew has installed.
# Sourced by scripts/brew-audit.sh and doctor.sh, so the two always agree.
# Bash 3.2 is enough.
#
# brew_drift <repo folder> sets, one name per line (empty when there is nothing):
#   DRIFT_UNTRACKED_FORMULAE  installed (leaves), listed nowhere
#   DRIFT_UNTRACKED_CASKS     installed, listed nowhere
#   DRIFT_MISSING_FORMULAE    in the Brewfile, not installed
#   DRIFT_MISSING_CASKS       in the Brewfile, not installed
#   DRIFT_BOTH                installed as a formula and as a cask
#
# "Listed" means the root Brewfile or any preset in Brewfile.d/ (the optional ones, such as
# security, are listed on purpose). A tap-qualified name (user/tap/name) counts as name.
# Names in the ignore list are left out of the two "untracked" lists. The list lives
# outside the repository, because what is on it is personal:
#   ${DOTFILES_BREW_IGNORE:-~/.config/dotfiles/brew-ignore}
# one name per line; "cask:steam" or "brew:go" limits it to one kind; # starts a comment.
# A Brewfile formula that macOS provides itself (/usr/bin/<name>) counts as installed.

BREW_IGNORE_FILE="${DOTFILES_BREW_IGNORE:-$HOME/.config/dotfiles/brew-ignore}"

# _bd_names <type> — reads Brewfile text on stdin; the names of one type, tap prefix removed
_bd_names() {
  grep -E "^$1[[:space:]]+\"" 2>/dev/null \
    | sed 's/^[a-z]*[[:space:]]*"\([^"]*\)".*/\1/; s|.*/||' || true
}

_bd_sort() { LC_ALL=C sort -u; }

# _bd_ignored <brew|cask> — names on the ignore list that apply to that kind
_bd_ignored() {
  [ -f "$BREW_IGNORE_FILE" ] || return 0
  sed 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//' "$BREW_IGNORE_FILE" \
    | awk -v kind="$1" 'NF { n=$0; if (n ~ /^(brew|cask):/) { k=substr(n,1,index(n,":")-1); n=substr(n,index(n,":")+1); if (k!=kind) next } print n }'
}

brew_drift() {
  local root="$1" root_text all_text
  root_text="$(cat "$root/Brewfile" 2>/dev/null || true)"
  # the root Brewfile and every preset: all of it is "listed"
  all_text="$(cat "$root/Brewfile" "$root"/Brewfile.d/* 2>/dev/null || true)"

  local declared_f declared_c known_f known_c
  declared_f="$(_bd_names brew <<< "$root_text" | _bd_sort)"
  declared_c="$(_bd_names cask <<< "$root_text" | _bd_sort)"
  known_f="$( { _bd_names brew <<< "$all_text"; _bd_ignored brew; } | grep . | _bd_sort || true)"
  known_c="$( { _bd_names cask <<< "$all_text"; _bd_ignored cask; } | grep . | _bd_sort || true)"

  local formulae casks
  local leaves_full
  leaves_full="$(brew leaves 2>/dev/null | _bd_sort)"
  formulae="$(brew list --formula 2>/dev/null | sed 's|.*/||' | _bd_sort)"
  casks="$(brew list --cask 2>/dev/null | sed 's|.*/||' | _bd_sort)"

  # compared by short name, reported by the name brew gave (user/tap/name), so that
  # --fix writes the tap and a formula from another tap is not taken for a listed one
  DRIFT_UNTRACKED_FORMULAE=""
  local leaf
  while IFS= read -r leaf; do
    [ -n "$leaf" ] || continue
    grep -qxF -- "${leaf##*/}" <<< "$known_f" || DRIFT_UNTRACKED_FORMULAE="$DRIFT_UNTRACKED_FORMULAE$leaf"$'\n'
  done <<< "$leaves_full"
  DRIFT_UNTRACKED_FORMULAE="$(printf '%s' "$DRIFT_UNTRACKED_FORMULAE" | LC_ALL=C sort -u)"
  DRIFT_UNTRACKED_CASKS="$(comm -23 <(printf '%s\n' "$casks") <(printf '%s\n' "$known_c") | grep . || true)"
  DRIFT_MISSING_CASKS="$(comm -23 <(printf '%s\n' "$declared_c") <(printf '%s\n' "$casks") | grep . || true)"
  DRIFT_BOTH="$(comm -12 <(printf '%s\n' "$formulae") <(printf '%s\n' "$casks") | grep . || true)"

  local missing="" name
  missing="$(comm -23 <(printf '%s\n' "$declared_f") <(printf '%s\n' "$formulae") | grep . || true)"
  DRIFT_MISSING_FORMULAE=""
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    [ -x "/usr/bin/$name" ] && continue     # macOS has it
    DRIFT_MISSING_FORMULAE="$DRIFT_MISSING_FORMULAE$name"$'\n'
  done <<< "$missing"
  DRIFT_MISSING_FORMULAE="${DRIFT_MISSING_FORMULAE%$'\n'}"
}

# brew_drift_ignore <name>... — add names to the ignore list ("cask:steam" for one kind)
brew_drift_ignore() {
  local n
  mkdir -p "$(dirname "$BREW_IGNORE_FILE")"
  [ -f "$BREW_IGNORE_FILE" ] || printf '%s\n' '# Packages doctor and brew-audit should not ask about (one per line; cask:name or brew:name for one kind).' > "$BREW_IGNORE_FILE"
  for n in "$@"; do
    case "$n" in ''|*[!A-Za-z0-9@._+/:-]*) echo "not a package name: $n" >&2; return 1 ;; esac
    grep -qxF "$n" "$BREW_IGNORE_FILE" || printf '%s\n' "$n" >> "$BREW_IGNORE_FILE"
  done
}
