#!/usr/bin/env bash
# Tests for scripts/lib/brew-drift.sh, brew-audit.sh and the Brewfile Drift part of doctor.sh.
# brew is a stand-in that answers from files; nothing is installed or read from the real Homebrew.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1)); else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi; }
flat() { tr '\n' ' ' | sed 's/ *$//'; }

mkdir -p "$TMP/bin" "$TMP/repo/Brewfile.d" "$TMP/home" "$TMP/state"
B="$TMP/state"; export B
cat > "$TMP/bin/brew" <<'STUB'
#!/bin/sh
case "$1 $2" in
  "leaves "*)       cat "$B/leaves" ;;
  "list --formula") cat "$B/formulae" ;;
  "list --cask")    cat "$B/casks" ;;
esac
STUB
chmod +x "$TMP/bin/brew"

cat > "$TMP/repo/Brewfile" <<'BREWFILE'
brew "bat"
brew "oh-my-posh"
brew "awk"
brew "wanted-but-absent"
cask "iterm2"
cask "absent-app"
BREWFILE
printf 'brew "nmap"\ncask "wireshark-app"\n' > "$TMP/repo/Brewfile.d/security"
# leaves and formulae as brew prints them: a tapped formula comes with its tap
printf 'bat\njandedobbeleer/oh-my-posh/oh-my-posh\nnmap\nstray-tool\nboth-ways\nsomeone/tap/tapped-stray\n' > "$B/leaves"
printf 'bat\noh-my-posh\nnmap\nstray-tool\nboth-ways\n' > "$B/formulae"
printf 'iterm2\nwireshark-app\nstray-app\nsteam\nboth-ways\n' > "$B/casks"

# one variable of brew_drift, run in a clean shell
drift() {
  env HOME="$TMP/home" PATH="$TMP/bin:$PATH" DOTFILES_BREW_IGNORE="$TMP/home/ignore" B="$B" \
    bash -c ". '$REPO_ROOT/scripts/lib/brew-drift.sh'; brew_drift '$TMP/repo'; printf '%s' \"\$$1\""
}

echo "── what is listed"
eq "a tap-qualified formula counts as its plain name" "$(drift DRIFT_UNTRACKED_FORMULAE | grep -c oh-my-posh)" "0"
eq "a stray from a tap is reported with its tap" "$(drift DRIFT_UNTRACKED_FORMULAE | flat)" "both-ways someone/tap/tapped-stray stray-tool"
eq "a formula in a preset is listed" "$(drift DRIFT_UNTRACKED_FORMULAE | grep -c nmap)" "0"
eq "a cask in a preset is listed" "$(drift DRIFT_UNTRACKED_CASKS | flat)" "both-ways steam stray-app"

echo "── what is missing"
eq "a formula that is not installed" "$(drift DRIFT_MISSING_FORMULAE | flat)" "wanted-but-absent"
eq "a formula macOS provides (/usr/bin/awk) counts as installed" "$(drift DRIFT_MISSING_FORMULAE | grep -c '^awk$')" "0"
eq "a cask that is not installed" "$(drift DRIFT_MISSING_CASKS | flat)" "absent-app"
eq "installed as formula and cask" "$(drift DRIFT_BOTH | flat)" "both-ways"

echo "── the ignore list"
printf '# personal\nsteam\ncask:stray-app   # a comment\nbrew:stray-tool\ncask:stray-tool\n' > "$TMP/home/ignore"
eq "a plain name is ignored" "$(drift DRIFT_UNTRACKED_CASKS | flat)" "both-ways"
eq "brew:name ignores only the formula" "$(drift DRIFT_UNTRACKED_FORMULAE | grep -c '^stray-tool$')" "0"
printf 'cask:both-ways\n' > "$TMP/home/ignore"
eq "cask:name does not hide the formula" "$(drift DRIFT_UNTRACKED_FORMULAE | grep -c '^both-ways$')" "1"
rm -f "$TMP/home/ignore"

echo "── brew-audit.sh"
mkdir -p "$TMP/co/scripts/lib"
cp "$REPO_ROOT/scripts/brew-audit.sh" "$TMP/co/scripts/"
cp "$REPO_ROOT/scripts/lib/brew-drift.sh" "$TMP/co/scripts/lib/"
cp "$TMP/repo/Brewfile" "$TMP/co/Brewfile"
cp -R "$TMP/repo/Brewfile.d" "$TMP/co/"
audit() {
  env HOME="$TMP/home" PATH="$TMP/bin:$PATH" DOTFILES_BREW_IGNORE="$TMP/home/ignore" B="$B" \
    bash "$TMP/co/scripts/brew-audit.sh" "$@" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'
}
audit_rc() {
  env HOME="$TMP/home" PATH="$TMP/bin:$PATH" DOTFILES_BREW_IGNORE="$TMP/home/ignore" B="$B" \
    bash "$TMP/co/scripts/brew-audit.sh" "$@" >/dev/null 2>&1; echo $?
}
out="$(audit)"
eq "the report names a stray formula"      "$(grep -c 'stray-tool' <<<"$out")" "1"
eq "the report does not name a listed one" "$(grep -c 'nmap' <<<"$out")" "0"
eq "the report offers --ignore"            "$(grep -c -e '--ignore' <<<"$out")" "1"
eq "the report names the doubled one"      "$(grep -c 'formula AND as a cask' <<<"$out")" "1"
audit --ignore steam cask:kodi >/dev/null
eq "--ignore writes the list" "$(grep -c -E '^(steam|cask:kodi)$' "$TMP/home/ignore")" "2"
audit --ignore steam >/dev/null
eq "--ignore does not repeat a name" "$(grep -c '^steam$' "$TMP/home/ignore")" "1"
eq "--ignore without a name stops" "$(audit_rc --ignore)" "1"
eq "--ignore refuses a doubtful name" "$(audit_rc --ignore 'a b;rm')" "1"
audit --fix >/dev/null
eq "--fix adds the stray formula" "$(grep -c '^brew "stray-tool"' "$TMP/co/Brewfile")" "1"
eq "--fix writes a tapped formula with its tap" "$(grep -c '^brew "someone/tap/tapped-stray"' "$TMP/co/Brewfile")" "1"
eq "--fix does not add an ignored cask" "$(grep -c '"steam"' "$TMP/co/Brewfile")" "0"
eq "--fix does not add a preset's package" "$(grep -c '^brew "nmap"' "$TMP/co/Brewfile")" "0"

echo "── doctor.sh"
if [ "$(uname -s)" = Darwin ]; then
  dout="$(env HOME="$TMP/home" PATH="$TMP/bin:$PATH" DOTFILES_BREW_IGNORE="$TMP/home/ignore" B="$B" \
    bash "$REPO_ROOT/doctor.sh" --only drift 2>&1 | sed 's/\x1b\[[0-9;]*m//g')"
  eq "doctor counts the drift" "$(grep -c 'not in the Brewfile or a preset' <<<"$dout")" "1"
  eq "doctor names the doubled one" "$(grep -c 'both formula and cask' <<<"$dout")" "1"
else
  echo "  - doctor's drift check is macOS only: skipped"
fi

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
