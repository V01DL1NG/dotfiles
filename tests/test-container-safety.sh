#!/usr/bin/env bash
# test-container-safety.sh — profile containers from other people are data.
# profile.sh must never run one, and may only write the files profiles use.
# The "hostile" files here only create a marker file. Temp HOMEs only.
# shellcheck disable=SC2016  # literal $HOME is the container format
set -uo pipefail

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
for stub in brew oh-my-posh ghostty kitty; do
  printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/$stub"; chmod +x "$TMP/bin/$stub"
done
# curl stub: "downloads" $SERVE and notes where it was told to save it
cat > "$TMP/bin/curl" <<'STUB'
#!/bin/sh
while [ "$1" != -o ]; do shift; done
cp "$SERVE" "$2"; printf '%s\n' "$2" > "$SAVED_AS"
ls -ld "$(dirname "$2")" | cut -c1-10 > "$SAVED_AS.dirmode"
STUB
chmod +x "$TMP/bin/curl"

MARK="$TMP/ran"
new_home() { FAKE_HOME="$TMP/$1/home"; mkdir -p "$FAKE_HOME"; rm -f "$MARK"; }
in_home() {
  env HOME="$FAKE_HOME" PATH="$TMP/bin:$PATH" MARK="$MARK" SERVE="${SERVE:-}" SAVED_AS="$TMP/saved-as" \
    DOTFILES_ITERM_APP="$FAKE_HOME/iTerm.app" "$@"
}
profile() { in_home bash "$REPO_ROOT/scripts/profile.sh" "$@"; }
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }

# make <file> <entry>… — a container whose script body leaves a marker
make() {
  local file="$1" e; shift
  {
    printf '#!/usr/bin/env bash\n# Name:     test\n# Desc:     d\n# Base:     b\n# Created:  c\n# Tools:    \n\n'
    printf 'touch "$MARK"\n'
    printf '_FILES=(\n'
    for e in "$@"; do printf "  '%s'\n" "$e"; done
    printf ')\n'
    printf 'touch "$MARK"\n'
  } > "$file"
}
GOOD_RC="\$HOME/.zshrc|$(b64 'echo new-rc
')"
GOOD_KITTY="\$HOME/.config/kitty/kitty.conf|$(b64 'font_size 14
')"
make "$TMP/good.sh" "$GOOD_RC" "$GOOD_KITTY"
untouched() { eq "$1: nothing written in HOME" "$(find "$FAKE_HOME" -type f | wc -l | tr -d ' ')" "0"; }
not_run()   { check "$1: the file's code did not run" test ! -e "$MARK"; }

# ════════════════════════════════════════════════
section "looking never runs the file"
new_home info
out="$(profile info "$TMP/good.sh" 2>&1)"; eq "info: exit 0" "$?" "0"
not_run info
check "info lists the destinations" grep -qF "$FAKE_HOME/.config/kitty/kitty.conf" <<<"$out"
untouched info
profile diff "$TMP/good.sh" >/dev/null 2>&1
not_run diff; untouched diff
printf 'touch "$MARK"\necho looks harmless\n' > "$TMP/script-only.sh"
new_home scriptonly
refute "info refuses a script with no file list" profile info "$TMP/script-only.sh"
not_run "script with no file list"

section "fetch, answered no"
new_home fetch-no; export SERVE="$TMP/good.sh"
echo n | profile fetch https://example.invalid/p >"$TMP/fetch.out" 2>&1
not_run "fetch, no"; untouched "fetch, no"
check "warns that a zshrc runs commands" grep -qi 'runs when you open a shell' "$TMP/fetch.out"
saved="$(cat "$TMP/saved-as" 2>/dev/null)"
refute "temp file name is not the literal template" grep -q 'XXXXXX' <<<"$saved"
eq "temp folder is private" "$(cat "$TMP/saved-as.dirmode" 2>/dev/null)" "drwx------"
check "temp file removed" test -n "$saved" -a ! -e "$saved"

section "fetch yes and import install the files without running the script"
for how in fetch import; do
  new_home "$how-yes"
  mkdir -p "$FAKE_HOME/.config/kitty"; echo old-rc > "$FAKE_HOME/.zshrc"
  if [ "$how" = fetch ]; then echo y | profile fetch https://example.invalid/p >/dev/null 2>&1
  else profile import "$TMP/good.sh" >/dev/null 2>&1; fi
  not_run "$how"
  eq "$how: zshrc installed" "$(cat "$FAKE_HOME/.zshrc")" "echo new-rc"
  eq "$how: kitty config installed" "$(cat "$FAKE_HOME/.config/kitty/kitty.conf" 2>/dev/null)" "font_size 14"
  eq "$how: old zshrc backed up" "$(cat "$FAKE_HOME"/.zshrc.backup.* 2>/dev/null)" "old-rc"
done

# ════════════════════════════════════════════════
section "containers that must be refused"
# refused <label> <file> — no command accepts it, nothing runs, nothing changes
refused() {
  local cmd
  new_home "refused"; rm -rf "$FAKE_HOME"; mkdir -p "$FAKE_HOME/.ssh"
  echo SECRET-CONTENT > "$FAKE_HOME/.ssh/private"
  for cmd in info diff import; do
    out="$(profile $cmd "$2" 2>&1)"; rc=$?
    if [ "$rc" -ne 0 ] && [ ! -e "$MARK" ] && ! grep -q SECRET-CONTENT <<<"$out" &&
       [ "$(find "$FAKE_HOME" -type f | wc -l | tr -d ' ')" = 1 ]; then
      pass "$1: $cmd refuses"
    else fail "$1: $cmd refuses (exit $rc)"; rm -f "$MARK"; fi
  done
}
n=0
for dest in \
  '$HOME/x$(touch $MARK)' \
  '$(touch $MARK)$HOME/.zshrc' \
  '$HOME/`touch $MARK`' \
  '$HOME/.ssh/private' \
  '$HOME/.ssh/authorized_keys' \
  '$HOME/.zshenv' \
  '$HOME/.zshrc2' \
  '/etc/hosts' \
  '$HOME/oh-my-posh/../.ssh/private' \
  '$HOME/oh-my-posh/sub/theme.json' \
  '$HOME/oh-my-posh/.hidden.json' \
  '$HOME/oh-my-posh/theme.sh' \
  '$HOME/Library/Application Support/iTerm2/DynamicProfiles/../../x.json' \
  '$USER/.zshrc'; do
  n=$((n + 1))
  # a good entry first: one bad entry must stop the whole install
  make "$TMP/bad$n.sh" "$GOOD_RC" "$dest|$(b64 x)"
  refused "$dest" "$TMP/bad$n.sh"
done
make "$TMP/b64.sh" '$HOME/.zshrc|not base64!'
refused "bad base64" "$TMP/b64.sh"
make "$TMP/nosep.sh" '$HOME/.zshrc'
refused "entry without content" "$TMP/nosep.sh"
make "$TMP/dup.sh" "$GOOD_RC" "$GOOD_RC"
refused "same destination twice" "$TMP/dup.sh"
make "$TMP/case.sh" "$GOOD_RC" "\$HOME/oh-my-posh/Theme.json|$(b64 '{}')" "\$HOME/oh-my-posh/theme.json|$(b64 '{}')"
refused "two names that differ only in case" "$TMP/case.sh"
make "$TMP/samename.sh" "\$HOME/oh-my-posh/p.json|$(b64 '{}')" "\$HOME/Library/Application Support/iTerm2/DynamicProfiles/p.json|$(b64 '{}')"
refused "one name in two folders" "$TMP/samename.sh"
make "$TMP/empty.sh"
refused "no files" "$TMP/empty.sh"
make "$TMP/two.sh" "$GOOD_RC"; printf '_FILES=(\n)\n' >> "$TMP/two.sh"
refused "two file lists" "$TMP/two.sh"
printf '_FILES=(\n  $(touch $MARK)\n)\n' > "$TMP/unquoted.sh"
refused "unquoted entry" "$TMP/unquoted.sh"
printf "_FILES=(\n  '%s'\n" "$GOOD_RC" > "$TMP/open.sh"
refused "unfinished file list" "$TMP/open.sh"

section "terminal control codes are not passed on"
ESC="$(printf '\033')"
make "$TMP/esc.sh" "\$HOME/.zshrc|$(b64 "echo hi ${ESC}[8mhidden")"
sed -i.bak "s/^# Name:     test/# Name:     ${ESC}]0;title$(printf '\007')test/" "$TMP/esc.sh"
new_home esc; echo 'echo hi' > "$FAKE_HOME/.zshrc"
refute "info output has no escape from the file" grep -q "${ESC}]0;" <<<"$(profile info "$TMP/esc.sh" 2>&1)"
out="$(profile diff "$TMP/esc.sh" 2>&1)"
refute "diff output has no escape from the file" grep -qF "${ESC}[8m" <<<"$out"
check "diff still shows the line" grep -qF 'hidden' <<<"$out"

section "diff compares hidden files too"
new_home dotdiff; printf 'echo mine\n' > "$FAKE_HOME/.zshrc"
out="$(profile diff "$TMP/good.sh" 2>&1)"
check "a changed .zshrc is shown" grep -qF 'echo new-rc' <<<"$out"
refute "it does not claim there is no difference" grep -qF 'No differences found' <<<"$out"

section "text that only looks harmless"
# a backslash sequence becomes a real escape if it is ever printed with echo -e
new_home backslash
make "$TMP/bs.sh" '$HOME/oh-my-posh/a\033]0;TITLE\007.json|e30='
refute "a name with a backslash is refused" profile info "$TMP/bs.sh"
for cmd in info diff import; do
  refute "$cmd: no escape reaches the terminal" grep -qF "${ESC}]0;TITLE" <<<"$(profile $cmd "$TMP/bs.sh" 2>&1)"
done
make "$TMP/tools.sh" "$GOOD_RC"
sed -i.bak 's/^# Tools:    $/# Tools:    x\\033]0;TOOL\\007/' "$TMP/tools.sh"
out="$(profile import "$TMP/tools.sh" 2>&1)"
check "the odd tool name is shown as written" grep -qF '\033]0;TOOL' <<<"$out"
refute "and is not turned into an escape" grep -qF "${ESC}]0;TOOL" <<<"$out"
bidi="$(printf '\342\200\256')"; c1="$(printf '\302\233')"
for loc in C en_US.UTF-8; do
  for ch in "$bidi" "$c1"; do
    make "$TMP/uni.sh" "\$HOME/oh-my-posh/a${ch}b.json|e30="
    refute "$loc: a name with hidden control characters is refused" in_home env LC_ALL=$loc bash "$REPO_ROOT/scripts/profile.sh" info "$TMP/uni.sh"
  done
done
make "$TMP/uni2.sh" "\$HOME/.zshrc|$(b64 "echo a${bidi}b${c1}31m")"
sed -i.bak "s/^# Desc:     d/# Desc:     d${bidi}${c1}x/" "$TMP/uni2.sh"
new_home uni; echo x > "$FAKE_HOME/.zshrc"
for cmd in info diff; do
  out="$(profile $cmd "$TMP/uni2.sh" 2>&1)"
  refute "$cmd: direction override removed" grep -qF "$bidi" <<<"$out"
  refute "$cmd: C1 control removed" grep -qF "$c1" <<<"$out"
done
for name in 'Hot Key (1).json' 'a+b@c,d=e.json'; do
  make "$TMP/ok.sh" "\$HOME/Library/Application Support/iTerm2/DynamicProfiles/$name|e30="
  check "an ordinary name is accepted: $name" profile info "$TMP/ok.sh"
done

section "an install happens completely or not at all"
long="$(printf 'a%.0s' $(seq 1 300))"
make "$TMP/long.sh" "$GOOD_RC" "\$HOME/oh-my-posh/$long.json|e30="
new_home long; echo old-rc > "$FAKE_HOME/.zshrc"
refute "a name too long to write is refused" profile import "$TMP/long.sh"
eq "zshrc untouched" "$(cat "$FAKE_HOME/.zshrc")" "old-rc"
new_home blocked; echo old-rc > "$FAKE_HOME/.zshrc"; echo i-am-a-file > "$FAKE_HOME/.config"
refute "a folder that cannot be made stops the install" profile import "$TMP/good.sh"
eq "zshrc untouched" "$(cat "$FAKE_HOME/.zshrc")" "old-rc"
new_home isdir; echo old-rc > "$FAKE_HOME/.zshrc"; mkdir -p "$FAKE_HOME/.config/kitty/kitty.conf"
refute "a folder where a file should go stops the install" profile import "$TMP/good.sh"
eq "zshrc untouched" "$(cat "$FAKE_HOME/.zshrc")" "old-rc"

section "decoding uses the form this system has"
printf '#!/bin/sh\n[ "$1" = -D ] && exec /usr/bin/base64 -D\nexit 64\n' > "$TMP/old-base64"
if [ "$(uname -s)" = Darwin ]; then
  mkdir -p "$TMP/oldmac"; cp "$TMP/old-base64" "$TMP/oldmac/base64"; chmod +x "$TMP/oldmac/base64"
  new_home oldmac
  check "works where base64 only knows -D (older macOS)" \
    in_home env PATH="$TMP/oldmac:$TMP/bin:$PATH" bash "$REPO_ROOT/scripts/profile.sh" info "$TMP/good.sh"
fi


for p in velvet catppuccin minimal streetpunk; do
  new_home "pack-$p"
  check "$p packs" profile pack "$p" -o "$FAKE_HOME/c.sh"
  check "$p: info accepts it" profile info "$FAKE_HOME/c.sh"
  mkdir -p "$FAKE_HOME/iTerm.app"
  check "$p: import accepts it" profile import "$FAKE_HOME/c.sh"
  mv "$FAKE_HOME/.zshrc" "$FAKE_HOME/by-import"
  check "$p: it still installs by itself" in_home bash "$FAKE_HOME/c.sh"
  check "$p: both ways give the same .zshrc" cmp -s "$FAKE_HOME/by-import" "$FAKE_HOME/.zshrc"
done

section "the installer inside a container does not evaluate destinations"
new_home inner
profile pack minimal -o "$FAKE_HOME/c.sh" >/dev/null 2>&1
awk -v bad="  '\$HOME/x\$(touch \$MARK)|aGk='" '{print} /^_FILES=\(/ {print bad}' "$FAKE_HOME/c.sh" > "$FAKE_HOME/t.sh"
in_home bash "$FAKE_HOME/t.sh" --info >/dev/null 2>&1
not_run "standalone --info"
in_home bash "$FAKE_HOME/t.sh" >/dev/null 2>&1
not_run "standalone install"

section "export"
new_home export
printf 'OMP_THEME="$HOME/oh-my-posh/t$(touch $MARK).json"\neval "$(oh-my-posh init zsh)"\n' > "$FAKE_HOME/.zshrc"
(cd "$FAKE_HOME" && profile export -o e.sh >/dev/null 2>&1)
not_run "export does not evaluate the theme line"
check "and its container is accepted" profile info "$FAKE_HOME/e.sh"
for form in '$HOME/oh-my-posh/mine.omp.json' '${HOME}/oh-my-posh/mine.omp.json' '~/oh-my-posh/mine.omp.json'; do
  printf 'OMP_THEME="%s"\neval "$(oh-my-posh init zsh)"\n' "$form" > "$FAKE_HOME/.zshrc"
  mkdir -p "$FAKE_HOME/oh-my-posh"; echo '{}' > "$FAKE_HOME/oh-my-posh/mine.omp.json"
  (cd "$FAKE_HOME" && profile export -o e.sh >/dev/null 2>&1)
  check "theme written as $form is captured" grep -qF "'\$HOME/oh-my-posh/mine.omp.json|" "$FAKE_HOME/e.sh"
done
mkdir -p "$FAKE_HOME/themes"; echo '{}' > "$FAKE_HOME/themes/other.json"
printf 'OMP_THEME="$HOME/themes/other.json"\neval "$(oh-my-posh init zsh)"\n' > "$FAKE_HOME/.zshrc"
dp="$FAKE_HOME/Library/Application Support/iTerm2/DynamicProfiles"; mkdir -p "$dp"
echo '{}' > "$dp/it's.json"; echo '{}' > "$dp/fine one.json"
out="$(cd "$FAKE_HOME" && profile export -o e.sh 2>&1)"
check "says a theme elsewhere is left out" grep -q 'other.json.*not included' <<<"$out"
check "says an unsafe file name is left out" grep -q "it's.json.*not included" <<<"$out"
check "what remains is accepted" profile info "$FAKE_HOME/e.sh"
printf 'OMP_THEME="$(brew --prefix)/themes/x.json"\neval "$(oh-my-posh init zsh)"\n' > "$FAKE_HOME/.zshrc"
out="$(cd "$FAKE_HOME" && profile export -o e.sh 2>&1)"
check "says when the theme cannot be worked out" grep -q 'brew --prefix.*not included' <<<"$out"
check "the next step offered does not run the file" grep -qF 'profile.sh import' <<<"$out"
(cd "$FAKE_HOME" && profile export --name "$(printf 'n\ntouch "$MARK"')" -o h.sh >/dev/null 2>&1)
rm -f "$MARK"; in_home bash "$FAKE_HOME/h.sh" --info >/dev/null 2>&1
not_run "a name with a new line cannot add code"

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
