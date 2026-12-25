#!/usr/bin/env bash
# test-relocate.sh — the one-time repair for setups made before the repo had
# folders. Uses temp copies of the repo, temp HOMEs and made-up local files;
# never touches the real HOME. Must run on bash 3.2.
# shellcheck disable=SC2088  # ~ is literal text in check labels
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }
has()     { if grep -qE -- "$3" <<<"$2"; then pass "$1"; else fail "$1 (no match for '$3')"; fi; }
hasnt()   { if grep -qE -- "$3" <<<"$2"; then fail "$1 (matched '$3')"; else pass "$1"; fi; }

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
# the installer reloads a running tmux: nothing here may find the real server
unset TMUX; export TMUX_TMPDIR="$TMP/no-tmux"; mkdir -p "$TMUX_TMPDIR"
BASH_BIN="${BASH:-bash}"
LOCALS="gitconfig ssh_config statusline-config.json"
# link under HOME | old path in the repo | new path
LINKS=".tmux.conf|tmux.conf|config/tmux.conf
.config/nvim/init.lua|init.lua|config/init.lua
.gitconfig|gitconfig|config/gitconfig
.ssh/config|ssh_config|config/ssh_config
.tmux/now-playing.sh|now-playing.sh|scripts/now-playing.sh"

mkdir -p "$TMP/bin"
for stub in brew oh-my-posh curl dockutil npm nvim tmux delta fzf defaults killall \
            osascript sudo nowplaying-cli lua-language-server shellcheck pyright \
            typescript typescript-language-server bash-language-server; do
  printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/$stub"; chmod +x "$TMP/bin/$stub"
done

in_home() {
  env -u GIT_CONFIG_GLOBAL -u STATUSLINE_CONFIG_PATH -u DOTFILES_UPDATE_RESTARTED \
    HOME="$FAKE_HOME" XDG_CONFIG_HOME="$FAKE_HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CEILING_DIRECTORIES="$TMP" STATUSLINE_OUTPUT_PATH="$FAKE_HOME/statusline.sh" \
    PATH="$TMP/bin:$PATH" "$@" </dev/null
}
copy_tree() {
  local f
  while IFS= read -r -d '' f; do
    [ -e "$REPO_ROOT/$f" ] || continue
    mkdir -p "$1/$(dirname "$f")"; cp -p "$REPO_ROOT/$f" "$1/$f"
  done < <(git -C "$REPO_ROOT" ls-files -z -co --exclude-standard)
}
# made-up local files (a comment is valid in all three places that read them)
make_locals() {
  local n
  for n in $LOCALS; do
    printf '# MADE-UP-CONTENT of %s\n' "$n" > "$REPO/$n"; chmod 600 "$REPO/$n"
  done
}
make_links() {
  local link old new
  mkdir -p "$FAKE_HOME/.config/nvim" "$FAKE_HOME/.ssh" "$FAKE_HOME/.tmux"
  while IFS='|' read -r link old new; do ln -sfn "$REPO/$old" "$FAKE_HOME/$link"; done <<<"$LINKS"
  ln -sfn "$REPO/scripts/tmux-sessionizer.sh" "$FAKE_HOME/.tmux/tmux-sessionizer.sh"
  ln -sfn "$REPO/scripts/tmux-command-box.sh" "$FAKE_HOME/.tmux/tmux-command-box.sh"
}
# new_fixture <name> — an old setup: new tree, local files and links at old paths
new_fixture() {
  REPO="$TMP/$1/repo with space"; FAKE_HOME="$TMP/$1/home"
  mkdir -p "$REPO" "$FAKE_HOME"
  copy_tree "$REPO"; make_locals; make_links
}
plan()  { in_home "$BASH_BIN" -c '. "$1/scripts/lib/layout.sh" && layout_plan "$1"' _ "$REPO"; }
apply() { in_home "$BASH_BIN" -c 'set -euo pipefail; . "$1/scripts/lib/layout.sh"; layout_apply "$1"' _ "$REPO"; }
count() { printf '%s\n' "$1" | grep -c "^$2	"; }
mode()  { stat -f %Lp "$1" 2>/dev/null || stat -c %a "$1"; }
stamp() { printf '%s %s' "$(cksum < "$1")" "$(mode "$1")"; }
state() {
  local f
  for f in "$REPO"/gitconfig "$REPO"/ssh_config "$REPO"/statusline-config.json "$REPO"/config/*; do
    [ -f "$f" ] && printf '%s %s\n' "$f" "$(stamp "$f")"
  done
  find "$FAKE_HOME" -type l | LC_ALL=C sort | while IFS= read -r f; do printf '%s -> %s\n' "$f" "$(readlink "$f")"; done
}
# repaired <link under HOME> <new path>
repaired() {
  eq "$1 points at $2" "$(readlink "$FAKE_HOME/$1")" "$REPO/$2"
  check "$1 resolves" test -e "$FAKE_HOME/$1"
}

# ════════════════════════════════════════════════
section "plan changes nothing"
new_fixture plan
before="$(state)"; out="$(plan)"
eq "three moves" "$(count "$out" move)" "3"
eq "five re-links" "$(count "$out" relink)" "5"
eq "nothing touched" "$(state)" "$before"

# ════════════════════════════════════════════════
section "apply repairs an old setup"
new_fixture apply
for n in $LOCALS; do eval "was_${n//[.-]/_}=\"\$(stamp \"\$REPO/$n\")\""; done
out="$(apply)"; eq "exit 0" "$?" "0"
while IFS='|' read -r link old new; do repaired "$link" "$new"; done <<<"$LINKS"
for n in $LOCALS; do
  var="was_${n//[.-]/_}"
  eq "$n: same bytes and mode at config/" "$(stamp "$REPO/config/$n")" "${!var}"
  check "$n: gone from the old path" test ! -e "$REPO/$n"
done
hasnt "output shows no file contents" "$out" 'MADE-UP-CONTENT'
eq "sessionizer link unchanged" "$(readlink "$FAKE_HOME/.tmux/tmux-sessionizer.sh")" "$REPO/scripts/tmux-sessionizer.sh"
after="$(state)"
eq "second apply says nothing" "$(apply)" ""
eq "second apply changes nothing" "$(state)" "$after"
eq "nothing left to plan" "$(plan)" ""

section "only some local files"
new_fixture some; rm "$REPO/gitconfig" "$REPO/ssh_config" "$FAKE_HOME/.gitconfig" "$FAKE_HOME/.ssh/config"
check "one local file: succeeds" apply
check "one local file: moved" test -f "$REPO/config/statusline-config.json"
new_fixture none; (cd "$REPO" && rm $LOCALS)
check "no local files: succeeds" apply
repaired .tmux.conf config/tmux.conf
# links to files that never existed stay as they were
eq "no gitconfig: link left alone" "$(readlink "$FAKE_HOME/.gitconfig")" "$REPO/gitconfig"

# ════════════════════════════════════════════════
section "a file already at the new path"
new_fixture conflict
echo '# other' > "$REPO/config/gitconfig"
old_stamp="$(stamp "$REPO/gitconfig")"; new_stamp="$(stamp "$REPO/config/gitconfig")"
out="$(apply)"; eq "exit 0" "$?" "0"
eq "reports one conflict" "$(count "$out" conflict)" "1"
eq "old file untouched" "$(stamp "$REPO/gitconfig")" "$old_stamp"
eq "new file untouched" "$(stamp "$REPO/config/gitconfig")" "$new_stamp"
eq "~/.gitconfig still on the old file" "$(readlink "$FAKE_HOME/.gitconfig")" "$REPO/gitconfig"
repaired .ssh/config config/ssh_config
rm "$REPO/gitconfig"; apply >/dev/null
repaired .gitconfig config/gitconfig

# ════════════════════════════════════════════════
section "links and files that are not ours"
new_fixture foreign
mkdir -p "$TMP/foreign/other" "$TMP/foreign/second checkout"
echo x > "$TMP/foreign/other/tmux.conf"
ln -sfn "$TMP/foreign/other/tmux.conf" "$FAKE_HOME/.tmux.conf"
ln -sfn "$TMP/foreign/second checkout/init.lua" "$FAKE_HOME/.config/nvim/init.lua"
rm "$FAKE_HOME/.gitconfig"; echo '# a real file' > "$FAKE_HOME/.gitconfig"
rm "$FAKE_HOME/.tmux/now-playing.sh"
apply >/dev/null
eq "link into another folder kept" "$(readlink "$FAKE_HOME/.tmux.conf")" "$TMP/foreign/other/tmux.conf"
eq "link into another checkout kept" "$(readlink "$FAKE_HOME/.config/nvim/init.lua")" "$TMP/foreign/second checkout/init.lua"
check "regular file stays a regular file" test ! -L "$FAKE_HOME/.gitconfig"
eq "regular file keeps its contents" "$(cat "$FAKE_HOME/.gitconfig")" "# a real file"
check "missing link is not created" test ! -e "$FAKE_HOME/.tmux/now-playing.sh"

section "the repo reached through a linked folder"
new_fixture alias
ln -s "$REPO" "$TMP/alias/shortcut"
ln -sfn "$TMP/alias/shortcut/tmux.conf" "$FAKE_HOME/.tmux.conf"
apply >/dev/null
repaired .tmux.conf config/tmux.conf

section "local files that are links themselves"
new_fixture relative
mkdir -p "$TMP/relative/private"; mv "$REPO/gitconfig" "$TMP/relative/private/gitconfig"
(cd "$REPO" && ln -s "../private/gitconfig" gitconfig)
mv "$REPO/ssh_config" "$TMP/relative/private/ssh_config"; ln -s "$TMP/relative/private/ssh_config" "$REPO/ssh_config"
out="$(apply)"
eq "relative link reported" "$(count "$out" relative)" "1"
eq "relative link stays put" "$(readlink "$REPO/gitconfig")" "../private/gitconfig"
check "nothing created in its place" test ! -e "$REPO/config/gitconfig"
eq "~/.gitconfig not re-pointed" "$(readlink "$FAKE_HOME/.gitconfig")" "$REPO/gitconfig"
check "absolute link moved and still resolves" test -L "$REPO/config/ssh_config" -a -e "$REPO/config/ssh_config"
repaired .ssh/config config/ssh_config

section "a move that fails"
if [ "$(id -u)" = 0 ]; then
  echo "  - skipped as root"
else
  new_fixture readonly
  chmod 500 "$REPO/config"
  out="$(apply)"; rc=$?
  chmod 700 "$REPO/config"
  eq "exit 1" "$rc" "1"
  eq "three failures reported" "$(count "$out" failed)" "3"
  eq "~/.gitconfig unchanged" "$(readlink "$FAKE_HOME/.gitconfig")" "$REPO/gitconfig"
  check "local file still there" test -f "$REPO/gitconfig"
fi

# ════════════════════════════════════════════════
# An origin with two commits: the old layout, then this tree
ORIGIN="$TMP/origin"
mkdir -p "$ORIGIN"; copy_tree "$ORIGIN"
g() { env -u GIT_CONFIG_GLOBAL HOME="$TMP" GIT_CONFIG_NOSYSTEM=1 \
        GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid \
        GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid git "$@"; }
g -C "$ORIGIN" init -q
while IFS='|' read -r link old new; do
  [ -f "$ORIGIN/$new" ] && mv "$ORIGIN/$new" "$ORIGIN/$old"
done <<<"$LINKS"
g -C "$ORIGIN" add -A; g -C "$ORIGIN" commit -qm old
while IFS='|' read -r link old new; do
  [ -f "$ORIGIN/$old" ] && mv "$ORIGIN/$old" "$ORIGIN/$new"
done <<<"$LINKS"
g -C "$ORIGIN" add -A; g -C "$ORIGIN" commit -qm new

# new_clone <name> — an old setup, then a plain "git pull"
new_clone() {
  REPO="$TMP/$1/repo with space"; FAKE_HOME="$TMP/$1/home"
  mkdir -p "$TMP/$1" "$FAKE_HOME"
  g clone -q "$ORIGIN" "$REPO"
  g -C "$REPO" reset -q --hard HEAD~1
  make_locals; make_links
  g -C "$REPO" pull -q
}
run_update() { in_home "$BASH_BIN" "$REPO/update.sh" "$@" 2>&1; }
run_doctor() { in_home "$BASH_BIN" "$REPO/doctor.sh" 2>&1; }

section "update.sh --check after a plain git pull"
new_clone check
eq "the pull alone leaves tmux.conf dangling" "$([ -e "$FAKE_HOME/.tmux.conf" ] && echo ok || echo dangling)" "dangling"
before="$(state)"; out="$(run_update --check)"; eq "exit 0" "$?" "0"
for n in $LOCALS; do has "names the move of $n" "$out" "would move .*/$n .*config/$n"; done
while IFS='|' read -r link old new; do has "names the re-link of $link" "$out" "would re-link .*/$link .*$new"; done <<<"$LINKS"
eq "changes nothing" "$(state)" "$before"

section "doctor.sh reports an old setup"
out="$(run_doctor)"
eq "one warning per pending change" "$(grep -c 'old folder layout' <<<"$out")" "8"
has "says what to run" "$out" 'old folder layout.*\./update\.sh'

section "update.sh repairs it, with no state file"
out="$(run_update)"; eq "exit 0" "$?" "0"
while IFS='|' read -r link old new; do repaired "$link" "$new"; done <<<"$LINKS"
for n in $LOCALS; do check "$n moved" test -f "$REPO/config/$n" -a ! -e "$REPO/$n"; done
has "then goes on as before" "$out" 'No installed theme recorded'
hasnt "shows no file contents" "$out" 'MADE-UP-CONTENT'
eq "git sees a clean tree" "$(g -C "$REPO" status --porcelain)" ""
hasnt "doctor.sh is quiet afterwards" "$(run_doctor)" 'old folder layout'
hasnt "a second run has nothing to repair" "$(run_update)" 're-link|moved '

section "local files are ignored before and after"
new_clone ignored
eq "clean before the repair" "$(g -C "$REPO" status --porcelain)" ""

section "update.sh with a conflict"
new_clone clash
echo '# other' > "$REPO/config/gitconfig"
out="$(run_update)"; eq "exit 0" "$?" "0"
has "says how to merge" "$out" 'merge .*/gitconfig into .*config/gitconfig, remove .*run \./update\.sh again'
has "carries on" "$out" 'No installed theme recorded'
repaired .tmux.conf config/tmux.conf

# ════════════════════════════════════════════════
section "setup scripts wait for the repair"
# refuses <label> <local file> <script> [args…]
refuses() {
  local label="$1" name="$2" script="$3"; shift 3
  local before; before="$(state)"
  out="$(in_home bash "$REPO/$script" "$@" 2>&1)"; rc=$?
  check "$label: exits non-zero" test "$rc" -ne 0
  has "$label: says to run ./update.sh" "$out" '\./update\.sh'
  check "$label: nothing created in config/" test ! -e "$REPO/config/$name"
  eq "$label: files and links unchanged" "$(state)" "$before"
}
new_fixture guard
refuses "git-config.sh" gitconfig setup/git-config.sh
refuses "statusline-customize.sh" statusline-config.json setup/statusline-customize.sh --generate
if [ "$(uname -s)" = Darwin ]; then
  refuses "ssh-config.sh" ssh_config setup/ssh-config.sh
  before="$(state)"
  check "ssh-config.sh --status still runs" in_home bash "$REPO/setup/ssh-config.sh" --status
  eq "and writes nothing" "$(state)" "$before"
fi
before="$(state)"
check "statusline --status still runs" in_home bash "$REPO/setup/statusline-customize.sh" --status
eq "and writes nothing in the repo" "$(state)" "$before"
cp "$REPO/config/statusline-skeleton-config.json" "$FAKE_HOME/mine.json"
check "a chosen config path is not held back" \
  in_home env STATUSLINE_CONFIG_PATH="$FAKE_HOME/mine.json" bash "$REPO/setup/statusline-customize.sh" --generate

section "after a conflict the setup scripts still wait"
new_fixture guard2
echo '# other' > "$REPO/config/gitconfig"
before="$(state)"
check "git-config.sh refuses while both files exist" bash -c '! "$@"' _ env HOME="$FAKE_HOME" PATH="$TMP/bin:$PATH" bash "$REPO/setup/git-config.sh"
eq "and leaves the live link" "$(state)" "$before"

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
