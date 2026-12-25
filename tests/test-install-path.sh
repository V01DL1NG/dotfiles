#!/usr/bin/env bash
# test-install-path.sh — tests for profile install, update, backups and roles
# Runs scripts from a temp copy of the repo with a temp HOME and stubbed
# installers. Never touches real configs and never installs packages.
set -uo pipefail
export TMUX_PLUGIN_BASE=/nonexistent   # no downloads from a test

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
refute()  { local label="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$label"; else pass "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
trap 'rm -rf "$TMP"' EXIT
# the installer reloads a running tmux: nothing here may find the real server
unset TMUX; export TMUX_TMPDIR="$TMP/no-tmux"; mkdir -p "$TMUX_TMPDIR"

mkdir -p "$TMP/bin"
for stub in brew oh-my-posh curl dockutil; do
  printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/$stub"
  chmod +x "$TMP/bin/$stub"
done

# new_sandbox <name> — copy of the repo (no .git) plus an empty HOME
new_sandbox() {
  REPO="$TMP/$1/repo"; FAKE_HOME="$TMP/$1/home"
  mkdir -p "$REPO" "$FAKE_HOME"
  local f
  while IFS= read -r -d '' f; do
    [ -e "$REPO_ROOT/$f" ] || continue
    mkdir -p "$REPO/$(dirname "$f")"
    cp -p "$REPO_ROOT/$f" "$REPO/$f"
  done < <(git -C "$REPO_ROOT" ls-files -z -co --exclude-standard)
}

in_sandbox() {
  env -u GIT_CONFIG_GLOBAL -u XDG_CACHE_HOME HOME="$FAKE_HOME" \
    XDG_CONFIG_HOME="$FAKE_HOME/.config" GIT_CEILING_DIRECTORIES="$TMP" \
    PATH="$TMP/bin:$PATH" "$@"
}

# ════════════════════════════════════════════════
section "update.sh keeps local edits across runs"
new_sandbox upd
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
eq "state records the theme file" "$(grep -c 'dotfiles.omp.json=sha256:' "$FAKE_HOME/.config/dotfiles/state")" "1"
echo "# my edit" >> "$FAKE_HOME/.zshrc"
rm "$FAKE_HOME/oh-my-posh/dotfiles.omp.json"            # forces one real update
check "first update.sh run exits 0" in_sandbox bash "$REPO/update.sh" </dev/null
echo "# repo change" >> "$REPO/shell/zshrc.in"
printf 'n\n' | in_sandbox bash "$REPO/update.sh" >/dev/null 2>&1
check "local edit survives" grep -q '^# my edit$' "$FAKE_HOME/.zshrc"
in_sandbox bash "$REPO/update.sh" </dev/null >/dev/null 2>&1
check "edit survives the run after a declined conflict" grep -q '^# my edit$' "$FAKE_HOME/.zshrc"

section "update.sh with a state file that only records ~/.zshrc (old scripts wrote this)"
new_sandbox sparse
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
grep -v 'dotfiles.omp.json=' "$FAKE_HOME/.config/dotfiles/state" > "$FAKE_HOME/state.tmp"
mv "$FAKE_HOME/state.tmp" "$FAKE_HOME/.config/dotfiles/state"
check "exits 0" in_sandbox bash "$REPO/update.sh" </dev/null
eq "baseline recorded again" "$(grep -c 'dotfiles.omp.json=sha256:' "$FAKE_HOME/.config/dotfiles/state")" "1"

# ════════════════════════════════════════════════
section "update.sh replaces a symlinked destination"
new_sandbox link
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
printf 'outside\n' > "$FAKE_HOME/outside.json"
ln -sf "$FAKE_HOME/outside.json" "$FAKE_HOME/oh-my-posh/dotfiles.omp.json"
echo " " >> "$REPO/themes/styles/slabs/prompt.omp.json"   # repo change, so a write happens
printf 'y\n' | in_sandbox bash "$REPO/update.sh" >/dev/null 2>&1
eq "update.sh exits 0" "$?" "0"
eq "link target untouched" "$(cat "$FAKE_HOME/outside.json")" "outside"
check "destination is now a regular file" test ! -L "$FAKE_HOME/oh-my-posh/dotfiles.omp.json"

section "update.sh replaces a dangling symlink"
ln -sf "$FAKE_HOME/gone.json" "$FAKE_HOME/oh-my-posh/dotfiles.omp.json"
in_sandbox bash "$REPO/update.sh" </dev/null >/dev/null 2>&1
check "link target not created" test ! -e "$FAKE_HOME/gone.json"
check "destination is a regular file" test -f "$FAKE_HOME/oh-my-posh/dotfiles.omp.json" -a ! -L "$FAKE_HOME/oh-my-posh/dotfiles.omp.json"

# ════════════════════════════════════════════════
ITERM_DIR_REL="Library/Application Support/iTerm2/DynamicProfiles"
# old_install <sandbox> <profile> <prompt file in HOME> — what the profile
# installer left behind: a state naming the profile, with the files' hashes
old_install() {
  new_sandbox "$1"
  mkdir -p "$FAKE_HOME/.config/dotfiles" "$FAKE_HOME/oh-my-posh" "$FAKE_HOME/$ITERM_DIR_REL"
  printf '# old %s zshrc\nalias old=true\n' "$2" > "$FAKE_HOME/.zshrc"
  echo "old prompt" > "$FAKE_HOME/$3"
  echo '{"Profiles": []}' > "$FAKE_HOME/$ITERM_DIR_REL/streetpunk.json"
  { echo "profile=$2"
    local f
    for f in "$FAKE_HOME/.zshrc" "$FAKE_HOME/$3"; do
      echo "$f=sha256:$(shasum -a 256 "$f" | awk '{print $1}')"
    done
  } > "$FAKE_HOME/.config/dotfiles/state"
}
snapshot_home() { (cd "$FAKE_HOME" && find . -type f -exec shasum {} + | LC_ALL=C sort -k2); }

section "update.sh moves each old profile to its colours and style"
for pair in "velvet|velvet slabs" "catppuccin|catppuccin slabs" "streetpunk|streetpunk slabs" "minimal|velvet simple"; do
  old="${pair%%|*}"; new="${pair#*|}"
  old_install "mig-$old" "$old" .p10k.zsh
  in_sandbox bash "$REPO/update.sh" </dev/null > "$FAKE_HOME/../out" 2>&1
  check "$old: records $new" grep -qx "theme=$new" "$FAKE_HOME/.config/dotfiles/state"
  refute "$old: the unedited ~/.zshrc is replaced" grep -q '^alias old=true$' "$FAKE_HOME/.zshrc"
  check "$old: the old prompt file is left" grep -qx 'old prompt' "$FAKE_HOME/.p10k.zsh"
done
eq "the new iTerm2 profile is the only one" "$(ls "$FAKE_HOME/$ITERM_DIR_REL")" "dotfiles.json"
eq "a second run has no conflict" "$(in_sandbox bash "$REPO/update.sh" </dev/null 2>&1 | grep -c CONFLICT)" "0"

section "migration keeps an edited ~/.zshrc and its old prompt"
old_install mig-edited streetpunk oh-my-posh/streetpunk.omp.json
echo "# my edit" >> "$FAKE_HOME/.zshrc"; cp "$FAKE_HOME/.zshrc" "$TMP/mine"
before="$(snapshot_home)"
in_sandbox bash "$REPO/update.sh" --check </dev/null >/dev/null 2>&1
eq "--check changes nothing" "$(snapshot_home)" "$before"
out="$(printf 'n\n' | in_sandbox bash "$REPO/update.sh" 2>&1)"
check "asks about it" grep -q 'CONFLICT' <<<"$out"
check "keeps the file" cmp -s "$TMP/mine" "$FAKE_HOME/.zshrc"
check "the old prompt is still there" test -f "$FAKE_HOME/oh-my-posh/streetpunk.omp.json"

section "update.sh with a recorded theme that is gone changes nothing"
new_sandbox gone
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
sed -i.bak 's/^theme=.*/theme=gone slabs/' "$FAKE_HOME/.config/dotfiles/state"
before="$(snapshot_home)"
out="$(in_sandbox bash "$REPO/update.sh" </dev/null 2>&1)"; status=$?
check "exits non-zero" test "$status" -ne 0
check "names it" grep -q "'gone'" <<<"$out"
check "nothing changed (the pre-update snapshot aside)" test "$(snapshot_home | grep -vE 'dotfiles-snapshots|\.local/state')" = "$(grep -vE 'dotfiles-snapshots|\.local/state' <<<"$before")"

section "update.sh does not switch to a prompt engine that is not installed"
old_install noomp catppuccin .p10k.zsh
mkdir -p "$TMP/noomp-bin"; printf '#!/bin/sh\nexit 0\n' > "$TMP/noomp-bin/brew"; chmod +x "$TMP/noomp-bin/brew"
before="$(snapshot_home)"
out="$(in_sandbox env PATH="$TMP/noomp-bin:/usr/bin:/bin" bash "$REPO/update.sh" </dev/null 2>&1)"; status=$?
check "exits non-zero" test "$status" -ne 0
check "says what is missing" grep -q 'oh-my-posh is not installed' <<<"$out"
eq "~/.zshrc and the state are unchanged" \
  "$(snapshot_home | grep -E '\./\.zshrc$|dotfiles/state$')" "$(grep -E '\./\.zshrc$|dotfiles/state$' <<<"$before")"

section "installing a theme"
new_sandbox inst
mkdir -p "$FAKE_HOME/$ITERM_DIR_REL"
echo 'mine' > "$FAKE_HOME/.zshrc_local"; echo 'old p10k' > "$FAKE_HOME/.p10k.zsh"
echo '{"Profiles": []}' > "$FAKE_HOME/$ITERM_DIR_REL/streetpunk.json"
check "installs green matrix" in_sandbox bash "$REPO/choose-profile.sh" green matrix
check "records it" grep -qx 'theme=green matrix' "$FAKE_HOME/.config/dotfiles/state"
eq "only the new iTerm2 file" "$(ls "$FAKE_HOME/$ITERM_DIR_REL")" "dotfiles.json"
check "the old one is backed up" sh -c 'ls "$1"/.dotfiles-backups/iterm2-dynamic-profiles/streetpunk.json.backup.*' _ "$FAKE_HOME"
check "switches to velvet simple" in_sandbox bash "$REPO/choose-profile.sh" velvet simple
eq "no green is left in the installed files" \
  "$(cd "$FAKE_HOME" && cat .zshrc .tmux.theme.conf .config/dotfiles/theme.lua "$ITERM_DIR_REL/dotfiles.json" | grep -ciE '#(00ff41|c8ffd4|020803)')" "0"
check "~/.zshrc_local and ~/.p10k.zsh are untouched" test "$(cat "$FAKE_HOME/.zshrc_local" "$FAKE_HOME/.p10k.zsh" | tr '\n' ,)" = "mine,old p10k,"
before="$(snapshot_home)"
sed -i.bak '/^accent=/d' "$REPO/themes/colours/green.conf"
refute "a broken colour file is refused" in_sandbox bash "$REPO/choose-profile.sh" green slabs
eq "and nothing changed" "$(snapshot_home)" "$before"

section "the picker"
new_sandbox pick
refute "without a terminal it refuses" in_sandbox bash "$REPO/choose-profile.sh" </dev/null
eq "and writes nothing" "$(snapshot_home)" ""
out="$(printf 'q\n' | in_sandbox env DOTFILES_PICKER=menu bash "$REPO/choose-profile.sh" 2>&1)"
check "quitting says nothing changed" grep -q 'Nothing changed' <<<"$out"
eq "and writes nothing" "$(snapshot_home)" ""
printf '4\n3\n' | in_sandbox env DOTFILES_PICKER=menu bash "$REPO/choose-profile.sh" >/dev/null 2>&1
check "the numbered menu installs the choice" grep -qx 'theme=green matrix' "$FAKE_HOME/.config/dotfiles/state"
# a stub fzf takes the first row: the current theme is listed first
mkdir -p "$FAKE_HOME/stub"; printf '#!/bin/sh\nhead -n 1\n' > "$FAKE_HOME/stub/fzf"; chmod +x "$FAKE_HOME/stub/fzf"
picked="$(PATH="$FAKE_HOME/stub:$PATH" bash -c '. "$1/scripts/lib/themes.sh"; . "$1/scripts/lib/theme-picker.sh"; pick_theme "$1" streetpunk matrix && echo "$PICKED_COLOUR $PICKED_STYLE"' _ "$REPO")"
eq "fzf: the current theme comes first" "$picked" "streetpunk matrix"
printf '#!/bin/sh\nexit 130\n' > "$FAKE_HOME/stub/fzf"
PATH="$FAKE_HOME/stub:$PATH" bash -c '. "$1/scripts/lib/themes.sh"; . "$1/scripts/lib/theme-picker.sh"; pick_theme "$1"' _ "$REPO" >/dev/null 2>&1
eq "fzf: Esc cancels" "$?" "130"
bad=""
for c in velvet catppuccin streetpunk green; do
  for s in "" simple slabs matrix; do
    [ -n "$(bash "$REPO/scripts/theme-preview.sh" "$c" $s 2>&1)" ] && bash "$REPO/scripts/theme-preview.sh" "$c" $s >/dev/null 2>&1 || bad="$bad $c-$s"
  done
done
eq "every preview draws" "$bad" ""

# ════════════════════════════════════════════════
DP_REL="Library/Application Support/iTerm2/DynamicProfiles"
BK_REL=".dotfiles-backups/iterm2-dynamic-profiles"
non_json() { find "$FAKE_HOME/$DP_REL" -mindepth 1 ! -name '*.json' | wc -l | tr -d ' '; }

section "re-install leaves only .json in DynamicProfiles"
new_sandbox bk
mkdir -p "$FAKE_HOME/Library/Application Support/iTerm2"
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
eq "only dotfiles.json" "$(ls "$FAKE_HOME/$DP_REL")" "dotfiles.json"
eq "one backup outside" "$(find "$FAKE_HOME/$BK_REL" -name 'dotfiles.json.backup.*' 2>/dev/null | wc -l | tr -d ' ')" "1"

section "backup_path never reuses a name"
if [ -f "$REPO_ROOT/scripts/lib/backup.sh" ]; then
  . "$REPO_ROOT/scripts/lib/backup.sh"
  first="$(HOME="$FAKE_HOME" backup_path "$FAKE_HOME/.zshrc" 20260101_000000)"; : > "$first"
  second="$(HOME="$FAKE_HOME" backup_path "$FAKE_HOME/.zshrc" 20260101_000000)"
  eq "second name gets a suffix" "$second" "$first.1"
else
  fail "scripts/lib/backup.sh missing"
fi

if bash -n "$REPO_ROOT/scripts/profile.sh" 2>/dev/null; then
section "exported container and rollback"
new_sandbox container
mkdir -p "$FAKE_HOME/Library/Application Support/iTerm2"
in_sandbox bash "$REPO/scripts/profile.sh" pack velvet slabs -o "$FAKE_HOME/v.profile.sh" >/dev/null
in_sandbox bash "$FAKE_HOME/v.profile.sh" >/dev/null
in_sandbox bash "$FAKE_HOME/v.profile.sh" >/dev/null
eq "container leaves only .json" "$(non_json)" "0"
cp "$FAKE_HOME/$DP_REL/dotfiles.json" "$FAKE_HOME/expected.json"
echo " " >> "$FAKE_HOME/$DP_REL/dotfiles.json"
printf '1\ny\n' | in_sandbox bash "$REPO/scripts/profile.sh" rollback >/dev/null 2>&1
check "rollback restores the iTerm2 profile" cmp -s "$FAKE_HOME/expected.json" "$FAKE_HOME/$DP_REL/dotfiles.json"
eq "rollback adds nothing to DynamicProfiles" "$(non_json)" "0"
else
  echo ""; echo "  ! container and rollback checks skipped: profile.sh needs bash 4+"
fi

section "doctor flags stray files"
mkdir -p "$FAKE_HOME/$DP_REL"
: > "$FAKE_HOME/$DP_REL/dotfiles.json.backup.x"
out="$(in_sandbox bash "$REPO/doctor.sh" 2>&1 || true)"
check "doctor warns" grep -q 'not a .json file' <<<"$out"

# ════════════════════════════════════════════════
section "profile switch keeps role blocks"
new_sandbox roles
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
printf '\n# <<< role:keys >>>\nalias kept=true\n# <<< /role:keys >>>\n' >> "$FAKE_HOME/.zshrc"
in_sandbox bash "$REPO/choose-profile.sh" velvet simple >/dev/null
eq "block kept once" "$(grep -c '^# <<< role:keys >>>$' "$FAKE_HOME/.zshrc")" "1"
check "block content kept verbatim" grep -q '^alias kept=true$' "$FAKE_HOME/.zshrc"
echo "# repo change" >> "$REPO/shell/zshrc.in"
printf 'y\n' | in_sandbox bash "$REPO/update.sh" >/dev/null 2>&1
check "repo change applied" grep -q '^# repo change$' "$FAKE_HOME/.zshrc"
eq "accepting the repo version keeps the role once" "$(grep -c '^alias kept=true$' "$FAKE_HOME/.zshrc")" "1"
echo "# second change" >> "$REPO/shell/zshrc.in"
printf 'n\n' | in_sandbox bash "$REPO/update.sh" >/dev/null 2>&1
check "a zshrc with roles is not auto-overwritten" test "$(grep -c '^# second change$' "$FAKE_HOME/.zshrc")" = "0"

section "unterminated role block"
printf '\n# <<< role:work >>>\nalias half=true\n' >> "$FAKE_HOME/.zshrc"
out="$(in_sandbox bash "$REPO/choose-profile.sh" velvet 2>&1)"
check "warns and names the role" grep -q "role:work" <<<"$out"
check "content recoverable from backup" grep -q '^alias half=true$' "$FAKE_HOME"/.zshrc.backup.*
check "complete block still kept" grep -q '^alias kept=true$' "$FAKE_HOME/.zshrc"

# ════════════════════════════════════════════════
# stub_scripts — every sibling script just logs its name and arguments
stub_scripts() {
  local f name
  for f in "$REPO"/*.sh "$REPO"/setup/*.sh; do
    name="$(basename "$f")"
    case "$name" in install-all.sh) continue ;; esac
    # shellcheck disable=SC2016  # expands inside the stub, not here
    printf '#!/usr/bin/env bash\necho "%s${*:+ $*}" >> "$HOME/calls"\n' "$name" > "$f"
  done
}

section "install-all profile step"
new_sandbox all; stub_scripts
in_sandbox bash "$REPO/install-all.sh" catppuccin </dev/null >/dev/null 2>&1
eq "profile installed once" "$(grep -c '^choose-profile.sh catppuccin$' "$FAKE_HOME/calls")" "1"
eq "old installers not called" "$(grep -cE '^(zshrc-config|setup|iterm-config|eza-config)\.sh' "$FAKE_HOME/calls")" "0"
: > "$FAKE_HOME/calls"; mkdir -p "$FAKE_HOME/.config/dotfiles"
echo "theme=velvet slabs" > "$FAKE_HOME/.config/dotfiles/state"
in_sandbox bash "$REPO/install-all.sh" </dev/null >/dev/null 2>&1
eq "recorded profile is left alone" "$(grep -c '^choose-profile.sh' "$FAKE_HOME/calls")" "0"
check "the rest still runs" grep -q '^ssh-config.sh' "$FAKE_HOME/calls"
: > "$FAKE_HOME/calls"; rm "$FAKE_HOME/.config/dotfiles/state"
in_sandbox bash "$REPO/install-all.sh" </dev/null >/dev/null 2>&1
eq "no profile yet: picker runs once" "$(grep -c '^choose-profile.sh$' "$FAKE_HOME/calls")" "1"
eq "bootstrap does not call the picker" "$(grep -c 'choose-profile.sh"$' "$REPO_ROOT/bootstrap.sh")" "0"

section "iTerm2 installed but never launched"
new_sandbox fresh; mkdir -p "$FAKE_HOME/iTerm.app"
in_sandbox env DOTFILES_ITERM_APP="$FAKE_HOME/iTerm.app" bash "$REPO/choose-profile.sh" velvet >/dev/null
check "dynamic profile installed" test -f "$FAKE_HOME/$DP_REL/dotfiles.json"
new_sandbox noiterm
in_sandbox env DOTFILES_ITERM_APP="$FAKE_HOME/none.app" bash "$REPO/choose-profile.sh" velvet >/dev/null
check "no iTerm2: nothing created" test ! -e "$FAKE_HOME/Library"

# ════════════════════════════════════════════════
section "old install path is gone"
cd "$REPO_ROOT" || exit 1
for f in zshrc-config.sh setup.sh iterm-config.sh eza-config.sh zshrc velvet.omp.json velvet.iterm2profile.json; do
  check "$f removed" test ! -e "$f"
done
eq "no references outside docs/" "$(git grep -nE '(zshrc-config|iterm-config|eza-config)\.sh|(^|[ /`])setup\.sh|velvet\.iterm2profile|/master/velvet\.omp\.json|SCRIPT_DIR/(zshrc|velvet\.omp)' -- ':!docs' ':!tests/test-install-path.sh')" ""

# ════════════════════════════════════════════════
section "machine still on the old symlink layout"
new_sandbox oldlayout
mkdir -p "$FAKE_HOME/Library/Application Support/iTerm2"
in_sandbox bash "$REPO/choose-profile.sh" velvet >/dev/null
cp "$FAKE_HOME/.zshrc" "$REPO/zshrc"; echo "# mine" >> "$REPO/zshrc"
ln -sf "$REPO/zshrc" "$FAKE_HOME/.zshrc"
ln -sf "$REPO/velvet.iterm2profile.json" "$FAKE_HOME/$DP_REL/old-velvet.json"
in_sandbox bash "$REPO/update.sh" </dev/null >/dev/null 2>&1
check "~/.zshrc is no longer a link" test -f "$FAKE_HOME/.zshrc" -a ! -L "$FAKE_HOME/.zshrc"
check "unlinking keeps the linked content" grep -q '^# mine$' "$FAKE_HOME/.zshrc"
check "a dead link is moved away" test ! -L "$FAKE_HOME/$DP_REL/old-velvet.json"

section "update.sh continues with the pulled version of itself"
new_sandbox reexec
in_sandbox bash "$REPO/choose-profile.sh" velvet simple >/dev/null
g() { in_sandbox git -c user.name=t -c user.email=t@example.com "$@"; }
g -C "$REPO" init -q -b main; g -C "$REPO" add -A; g -C "$REPO" commit -qm one
g clone -q "$REPO" "$FAKE_HOME/clone"
awk '/^# ── Determine installed profile/ {print "echo PULLED-VERSION-RAN"} {print}' "$REPO/update.sh" > "$REPO/u.tmp"
cat "$REPO/u.tmp" > "$REPO/update.sh"; rm "$REPO/u.tmp"
g -C "$REPO" commit -qam two
in_sandbox bash "$FAKE_HOME/clone/update.sh" </dev/null > "$FAKE_HOME/out" 2>&1
eq "new code ran exactly once" "$(grep -c '^PULLED-VERSION-RAN$' "$FAKE_HOME/out")" "1"

section "full setup gets a bash new enough for the later scripts"
new_sandbox bash4; stub_scripts
mkdir -p "$FAKE_HOME/newbin"
# the tools step "installs" a newer bash; later steps must use it
cat > "$REPO/setup/tools-config.sh" <<'STUB'
printf '#!/bin/sh\necho "$(basename "$1")" >> "$HOME/newbash"\n' > "$HOME/newbin/bash"
chmod +x "$HOME/newbin/bash"
STUB
env HOME="$FAKE_HOME" PATH="$FAKE_HOME/newbin:$TMP/bin:$PATH" /bin/bash "$REPO/install-all.sh" minimal </dev/null >/dev/null 2>&1
check "ssh-config.sh runs under the new bash" grep -q '^ssh-config.sh$' "$FAKE_HOME/newbash"
new_sandbox brewbash
mkdir -p "$FAKE_HOME/bin"
# shellcheck disable=SC2016  # expands inside the stub, not here
printf '#!/bin/sh\necho "$*" >> "$HOME/brew.log"\n' > "$FAKE_HOME/bin/brew"; chmod +x "$FAKE_HOME/bin/brew"
env HOME="$FAKE_HOME" PATH="$FAKE_HOME/bin:$PATH" _DOTFILES_FORCE_OS=macos bash "$REPO/setup/tools-config.sh" >/dev/null 2>&1
check "tools-config.sh installs bash" grep -qx 'install bash' "$FAKE_HOME/brew.log"
for f in Brewfile Brewfile.d/core Brewfile.d/dev; do
  check "$f lists bash" grep -qx 'brew "bash"' "$REPO_ROOT/$f"
done

section "docs: where ATUIN_SYNC=0 works"
# shellcheck disable=SC2016  # literal backticks from the docs
for f in docs/REFERENCE.md docs/HANDBOOK.md; do
  # ~/.zshrc_local loads after the sync has started, so it cannot turn it off
  check "$f points to ~/.zshenv" grep -qF 'ATUIN_SYNC=0` in `~/.zshenv`' "$REPO_ROOT/$f"
done

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
