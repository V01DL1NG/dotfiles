#!/usr/bin/env bash
# test-brewfile.sh — checks the Brewfiles and related repo rules
# Offline and read-only: never calls brew. Must run on bash 3.2.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }

cd "$REPO_ROOT" || exit 1

# ════════════════════════════════════════════════
section "ignore rules"
for f in .superpowers/other.md id_ed25519 id_github .worktrees/x; do
  check "$f is ignored" git check-ignore -q --no-index "$f"
done
for f in Brewfile Brewfile.d/core Brewfile.d/dev Brewfile.d/security; do
  if git check-ignore -q --no-index "$f"; then fail "$f is ignored"; else pass "$f not ignored"; fi
done

# ════════════════════════════════════════════════
FILES="Brewfile Brewfile.d/core Brewfile.d/dev"
CORE=Brewfile.d/core

# has <file> <type> <name>
has()  { grep -qxF "$2 \"$3\"" "$1"; }
# need <file> <type> <name>... / ban <file> <type> <name>...
need() { local f="$1" t="$2" n; shift 2; for n in "$@"; do check "$f has $t $n" has "$f" "$t" "$n"; done; }
ban()  {
  local f="$1" t="$2" n; shift 2
  for n in "$@"; do
    if has "$f" "$t" "$n"; then fail "$f still lists $t $n"; else pass "$f has no $t $n"; fi
  done
}
names() { sed -n "s/^$2 \"\([^\"]*\)\"\$/\1/p" "$1"; }

section "core lists what the configs need"
need "$CORE" brew bash bat btop eza fd fzf zoxide atuin direnv git git-delta lazygit \
  neovim ripgrep tmux pam-reattach nowplaying-cli oh-my-posh \
  zsh-autosuggestions zsh-history-substring-search zsh-syntax-highlighting gnupg

section "core covers the profile files"
# shellcheck source=scripts/lib/themes.sh
. "$REPO_ROOT/scripts/lib/themes.sh"
RC_DIR="$(mktemp -d)"
trap 'rm -rf "$RC_DIR"' EXIT
for p in $(theme_style_list "$REPO_ROOT"); do
  check "$p assembles" theme_assemble_zshrc "$REPO_ROOT" velvet "$p" "$RC_DIR/$p.zsh"
done
# Optional commands: the profiles guard them, so core need not install them
OPTIONAL="curl|yazi"
used="$( {
  grep -ohE 'command -v [a-zA-Z0-9_-]+' "$RC_DIR"/*.zsh | awk '{print $3}' | grep -vxE "$OPTIONAL"
  grep -ohE 'share/[a-zA-Z0-9_-]+/' "$RC_DIR"/*.zsh | cut -d/ -f2
  # plugins are looked up by name
  grep -ohE '_zsh_plugin [a-zA-Z0-9_-]+' "$RC_DIR"/*.zsh | awk '{print $2}'
} | sort -u )"
check "found tools in the profile files" test -n "$used"
for n in $used; do need "$CORE" brew "$n"; done

section "core covers the shared configs"
# Mason in config/init.lua installs language servers through npm
if grep -qE '"(pyright|ts_ls|bashls)"' config/init.lua; then need "$CORE" brew node; fi
check "themes use FiraCode Nerd Font" grep -rqE 'FiraCode ?Nerd ?Font' themes
for f in $FILES; do need "$f" cask font-fira-code-nerd-font; done

section "presets agree"
for n in $(names "$CORE" brew); do
  need Brewfile brew "$n"
  need Brewfile.d/dev brew "$n"
done

section "root has the new tools"
need Brewfile brew yazi tlrc fastfetch

section "no dead packages"
for f in $FILES; do
  for t in brew cask; do ban "$f" "$t" neofetch metasploit zap termshark gemini-cli; done
  ban "$f" cask powershell
  ban "$f" brew azure-cli
  ban "$f" brew docker-compose   # Docker Desktop brings it
  ban "$f" cask claude claude-code keka   # never installed here; claude is the native installer
  ban "$f" tap moncho/dry
done

section "owner choices"
for f in $FILES; do ban "$f" cask google-chrome github; done
need Brewfile cask spotify
ban Brewfile cask azure-cli   # not installed here, so not listed
ban Brewfile cask steam discord kodi sony-ps-remote-play
ban Brewfile brew gobuster hydra john-jumbo nmap
ban Brewfile cask caido ghidra qflipper wireshark-app
need Brewfile.d/security brew gobuster hydra john-jumbo nmap
need Brewfile.d/security cask caido ghidra qflipper wireshark-app
ban Brewfile.d/security brew ghidra   # installed as the cask

section "well formed"
for f in $FILES; do
  bad="$(grep -vE '^[[:space:]]*(#.*)?$' "$f" | grep -vE '^(tap|brew|cask|vscode) "[^"]+"$')"
  check "$f has only valid lines" test -z "$bad"
  dup="$(grep -vE '^[[:space:]]*(#.*)?$' "$f" | sort | uniq -d)"
  check "$f has no repeated lines" test -z "$dup"
done

# ════════════════════════════════════════════════
section "no stale references"
for word in neofetch gemini-cli 'dry|'; do
  if grep -qF "$word" scripts/brewfile-maker.sh; then fail "brewfile-maker.sh still mentions $word"
  else pass "brewfile-maker.sh does not mention $word"; fi
done

section "health check keeps the curated list"
if grep -qF 'brew-audit.sh --fix' doctor.sh; then fail "doctor.sh still recommends brew-audit.sh --fix"
else pass "doctor.sh does not recommend --fix"; fi

section "presets stay inside the root Brewfile"
for preset in Brewfile.d/*; do
  [ "$preset" = Brewfile.d/security ] && continue   # the optional add-on, kept out of the root on purpose
  while IFS= read -r line; do
    case "$line" in tap\ \"*|brew\ \"*|cask\ \"*|vscode\ \"*) ;; *) continue ;; esac
    if grep -qxF "$line" Brewfile; then pass "$preset: $line is in Brewfile"
    else fail "$preset lists $line, which the root Brewfile does not"; fi
  done < "$preset"
done

section "docs keep the curated list"
if grep -qF 'brew bundle dump' docs/HANDBOOK.md; then fail "HANDBOOK.md still says to dump over the Brewfile"
else pass "HANDBOOK.md does not overwrite the Brewfile"; fi

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
