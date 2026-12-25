#!/usr/bin/env bash
# test-layout.sh — the repo's folder layout: what sits at the top level, and
# that scripts still reach each other after living in folders.
# Runs scripts from a temp copy of the repo with a temp HOME and stub tools.
# Must run on bash 3.2.
set -uo pipefail
export TMUX_PLUGIN_BASE=/nonexistent   # no downloads from a test

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
trap 'rm -rf "$TMP"' EXIT
# the installer reloads a running tmux: nothing here may find the real server
unset TMUX; export TMUX_TMPDIR="$TMP/no-tmux"; mkdir -p "$TMUX_TMPDIR"
OS="$(uname -s)"

# ════════════════════════════════════════════════
section "top level"
eq "only the 12 files are at the top level" \
  "$(git -C "$REPO_ROOT" ls-files | grep -v / | LC_ALL=C sort | tr '\n' ' ')" \
  ".gitignore Brewfile README.md bootstrap-server.sh bootstrap.sh choose-profile.sh doctor.sh dot.sh install-all.sh role.sh test.sh update.sh "

# ════════════════════════════════════════════════
section "paths written in scripts exist"
missing="$(python3 - "$REPO_ROOT" <<'PY'
import os, re, subprocess, sys
root = sys.argv[1]
files = subprocess.check_output(
    ["git", "-C", root, "ls-files", "-co", "--exclude-standard", "*.sh"], text=True).split("\n")
local = {"config/gitconfig", "config/ssh_config", "config/statusline-config.json"}
pattern = re.compile(r"\$\{?(SCRIPT_DIR|REPO_ROOT|REPO_DIR|DOTFILES_DIR)\}?/([A-Za-z0-9_.\-/$*]+)")
at_root = {"REPO_ROOT": None, "REPO_DIR": {"bootstrap.sh", "scripts/snapshot.sh"},
           "DOTFILES_DIR": {"bootstrap-server.sh"}}
for f in files:
    if not f or f.startswith("tests/") or not os.path.isfile(os.path.join(root, f)):
        continue
    for var, rel in pattern.findall(open(os.path.join(root, f)).read()):
        rel = rel.rstrip("./")
        if "$" in rel or "*" in rel or rel in local or rel.endswith(".bak"):
            continue
        if var == "SCRIPT_DIR":
            base = os.path.dirname(f)
        elif at_root[var] is None or f in at_root[var]:
            base = ""
        else:
            continue
        if not os.path.exists(os.path.join(root, base, rel)):
            print(f"{f}: ${var}/{rel}")
PY
)"
if [ -z "$missing" ]; then pass "every written path exists"
else while IFS= read -r line; do fail "missing: $line"; done <<<"$missing"; fi

# ════════════════════════════════════════════════
# A throw-away copy of the repo, in a folder with a space in its name
mkdir -p "$TMP/bin"
for stub in brew oh-my-posh curl dockutil npm nvim tmux delta lua-language-server \
            shellcheck pyright typescript typescript-language-server \
            bash-language-server nowplaying-cli fzf defaults killall osascript sudo; do
  printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/$stub"; chmod +x "$TMP/bin/$stub"
done

# new_sandbox <name>
new_sandbox() {
  REPO="$TMP/$1/repo with space"; FAKE_HOME="$TMP/$1/home"
  mkdir -p "$REPO" "$FAKE_HOME" "$TMP/$1/elsewhere"
  local f
  while IFS= read -r -d '' f; do
    [ -e "$REPO_ROOT/$f" ] || continue
    mkdir -p "$REPO/$(dirname "$f")"
    cp -p "$REPO_ROOT/$f" "$REPO/$f"
  done < <(git -C "$REPO_ROOT" ls-files -z -co --exclude-standard)
}
in_sandbox() {
  env -u GIT_CONFIG_GLOBAL -u STATUSLINE_CONFIG_PATH -u DOCK_CONFIG_DIR \
    HOME="$FAKE_HOME" XDG_CONFIG_HOME="$FAKE_HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    GIT_CEILING_DIRECTORIES="$TMP" CALLS="$TMP/calls" PATH="$TMP/bin:$PATH" "$@" </dev/null
}
BASH_BIN="${BASH:-bash}"

# record <path> — replace a script with one that only notes how it was called
record() {
  mkdir -p "$(dirname "$1")"
  # shellcheck disable=SC2016  # expands inside the written script
  printf '#!/usr/bin/env bash\necho "$(basename "$0") $*" >> "$CALLS"\n' > "$1"
}

# ════════════════════════════════════════════════
section "install-all reaches every script"
new_sandbox all
record "$REPO/choose-profile.sh"
for f in "$REPO"/setup/*.sh; do [ -f "$f" ] && record "$f"; done
: > "$TMP/calls"
out="$(in_sandbox "$BASH_BIN" "$REPO/install-all.sh" velvet 2>&1)"
expected="tools-config.sh git-config.sh nvim-config.sh ssh-config.sh tmux-config.sh"
[ "$OS" = Darwin ] && expected="$expected macos-defaults.sh"
for s in $expected; do check "runs $s" grep -q "^$s " "$TMP/calls"; done
check "installs the profile" grep -q '^choose-profile.sh velvet' "$TMP/calls"
if grep -q 'not found' <<<"$out"; then fail "install-all reports a missing script"
else pass "install-all finds all its scripts"; fi

# ════════════════════════════════════════════════
section "role.sh reaches the Dock script"
new_sandbox role
record "$REPO/setup/dock-config.sh"
: > "$TMP/calls"
in_sandbox "$BASH_BIN" "$REPO/role.sh" apply work >/dev/null 2>&1
check "applies the Dock layout" grep -qx 'dock-config.sh --apply work' "$TMP/calls"

# ════════════════════════════════════════════════
section "brew-audit reaches the preset builder"
new_sandbox audit
record "$REPO/scripts/brewfile-maker.sh"
: > "$TMP/calls"
in_sandbox "$BASH_BIN" "$REPO/scripts/brew-audit.sh" --make-preset >/dev/null 2>&1
check "--make-preset launches it" grep -q '^brewfile-maker.sh' "$TMP/calls"

# ════════════════════════════════════════════════
# doctor.sh loads the font script into its own shell, so that must not move
# doctor's idea of where the repo is
section "loading the font script keeps the caller's folder"
# shellcheck disable=SC2016
eq "SCRIPT_DIR is untouched" \
  "$(bash -c 'SCRIPT_DIR=caller; FONT_CONFIG_SOURCE_ONLY=1 . "$1"; echo "$SCRIPT_DIR"' _ "$REPO_ROOT/setup/font-config.sh" 2>/dev/null)" \
  "caller"

# ════════════════════════════════════════════════
section "setup scripts link to files that exist"
new_sandbox links
# link_is <link under HOME> <path in the repo>
link_is() {
  local link="$FAKE_HOME/$1"
  eq "$1 links to $2" "$(readlink "$link")" "$REPO/$2"
  check "$1 resolves" test -e "$link"
}
check "nvim-config runs" in_sandbox "$BASH_BIN" "$REPO/setup/nvim-config.sh"
link_is .config/nvim/init.lua config/init.lua
check "git-config runs" in_sandbox "$BASH_BIN" "$REPO/setup/git-config.sh"
link_is .gitconfig config/gitconfig
# tmux-config needs bash 4+, which "bash" on PATH is
check "tmux-config runs" in_sandbox bash "$REPO/setup/tmux-config.sh"
link_is .tmux.conf config/tmux.conf
[ "$OS" = Darwin ] && link_is .tmux/now-playing.sh scripts/now-playing.sh
link_is .tmux/tmux-sessionizer.sh scripts/tmux-sessionizer.sh
link_is .tmux/tmux-command-box.sh scripts/tmux-command-box.sh
# shellcheck disable=SC2016
eq "ssh-config writes into config/" \
  "$(in_sandbox bash -c 'SSH_CONFIG_SOURCE_ONLY=1; . "$1"; echo "$SSH_CONFIG_FILE"' _ "$REPO/setup/ssh-config.sh" 2>/dev/null | tail -1)" \
  "$([ "$OS" = Darwin ] && echo "$REPO/config/ssh_config")"
check "tools-config parses" bash -n "$REPO/setup/tools-config.sh"

# ════════════════════════════════════════════════
section "commands start from the root and from elsewhere"
new_sandbox start
# starts <script> [args…]
starts() {
  local script="$1"; shift
  local from
  for from in "$REPO" "$TMP/start/elsewhere"; do
    check "$script $* (from $(basename "$from"))" \
      in_sandbox bash -c 'cd "$1" && shift && exec bash "$@"' _ "$from" "$REPO/$script" "$@"
  done
}
starts scripts/profile.sh help
starts scripts/brew-audit.sh --help
starts scripts/brewfile-maker.sh --list
starts setup/font-config.sh --status
starts setup/statusline-customize.sh --status
starts role.sh status
if [ "$OS" = Darwin ]; then
  starts setup/ssh-config.sh --status
  starts setup/macos-defaults.sh minimal --dry-run
  starts setup/dock-config.sh --apply work --dry-run
  starts setup/touchid-sudo.sh --dry-run
fi

# ════════════════════════════════════════════════
section "docs and messages use the new paths"
stale="$(cd "$REPO_ROOT" && git grep -nE \
  '(\./|dotfiles/)((tools|git|nvim|ssh|tmux|font|dock)-config|macos-defaults|touchid-sudo|statusline-customize|profile|brew-audit|brewfile-maker|test-[a-z-]+)\.sh' \
  -- README.md docs/REFERENCE.md docs/HANDBOOK.md docs/migration.md docs/ssh-config.md '*.sh' roles shell ':!tests')"
if [ -z "$stale" ]; then pass "nothing names an old path"
else while IFS= read -r line; do fail "old path: $line"; done <<<"$stale"; fi

broken="$(python3 - "$REPO_ROOT" <<'PY'
import os, re, sys
root = sys.argv[1]
for doc in ["README.md", "docs/REFERENCE.md", "docs/HANDBOOK.md", "docs/migration.md", "docs/ssh-config.md"]:
    text = open(os.path.join(root, doc)).read()
    for cmd in sorted(set(re.findall(r"(?<![\w./])\./([A-Za-z0-9_/-]+\.sh)\b", text))):
        if not os.path.exists(os.path.join(root, cmd)):
            print(f"{doc}: ./{cmd}")
    for target in re.findall(r"\]\(([^)\s]+)\)", text):
        path = target.split("#")[0]
        if path and "://" not in path and not os.path.exists(os.path.join(root, os.path.dirname(doc), path)):
            print(f"{doc}: link {target}")
PY
)"
if [ -z "$broken" ]; then pass "every command and link in the docs exists"
else while IFS= read -r line; do fail "missing: $line"; done <<<"$broken"; fi

# the old update.sh does not pull in --check mode, so a preview before the pull
# says nothing about the repair
note="$(awk '/^\*\*Updating from before the repo had folders/{s=1} /^$/{s=0} s' "$REPO_ROOT/docs/REFERENCE.md")"
pull="$(grep -n -m1 -F 'git pull --rebase' <<<"$note" | cut -d: -f1)"
look="$(grep -n -m1 -F './update.sh --check' <<<"$note" | cut -d: -f1)"
if [ -n "$pull" ] && [ -n "$look" ] && [ "$pull" -le "$look" ]; then
  pass "REFERENCE: pull first, then preview the repair"
else fail "REFERENCE: pull first, then preview the repair"; fi

# ════════════════════════════════════════════════
section "removed things stay removed"
for gone in profiles/p10k-velvet scripts/tmux-layout.sh scripts/touchid-sudo-diag.sh \
            scripts/iterm-option-meta.py; do
  eq "$gone is not tracked" "$(git -C "$REPO_ROOT" ls-files -- "$gone" | wc -l | tr -d ' ')" "0"
done
leftover="$(cd "$REPO_ROOT" && git grep -nE 'p10k-velvet|P10k Velvet|tmux-layout|touchid-sudo-diag|iterm-option-meta' \
  -- ':!docs/superpowers' ':!tests/test-layout.sh')"
if [ -z "$leftover" ]; then pass "nothing still names them"
else while IFS= read -r line; do fail "still named: $line"; done <<<"$leftover"; fi

# ════════════════════════════════════════════════
# cd "" stays put on bash 3.2, so a failed mktemp inside cd would hand the
# cleanup the current folder
section "no test can mistake the current folder for its temp folder"
eq "mktemp is never run inside cd" \
  "$(cd "$REPO_ROOT" && git grep -lE '^[^#]*cd "\$\(mktemp' -- '*.sh' | tr '\n' ' ')" ""

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
