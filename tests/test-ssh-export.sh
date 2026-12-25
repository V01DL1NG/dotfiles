#!/usr/bin/env bash
# test-ssh-export.sh — tests for scripts/ssh-export.sh
# Uses throwaway keys, a temporary HOME and a temporary GNUPGHOME.
# Never reads the real ~/.ssh. Must run on bash 3.2.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
EXPORT="$REPO_ROOT/scripts/ssh-export.sh"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }

REAL_GPG="$(command -v gpg || true)"
if [ -z "$REAL_GPG" ] || ! command -v ssh-keygen >/dev/null 2>&1; then
  echo "gpg or ssh-keygen not found — skipping"; exit 0
fi

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
export GNUPGHOME="$TMP/g"
cleanup() { gpgconf --kill gpg-agent >/dev/null 2>&1; chmod -R u+rw "$TMP" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

FAKE_HOME="$TMP/home"; SSH="$FAKE_HOME/.ssh"; OUT="$TMP/out"; WORK="$TMP/work"
mkdir -p "$GNUPGHOME" "$SSH" "$OUT" "$WORK" "$TMP/tmpdir" "$TMP/bin"
chmod 700 "$GNUPGHOME" "$SSH"
mkkey() { ssh-keygen -q -t ed25519 -N '' -C test -f "$1"; }
mkkey "$SSH/id_test"; mkkey "$SSH/id_other"

# gpg wrapper: logs the arguments and supplies a test passphrase
cat > "$TMP/bin/gpg" <<STUB
#!/bin/sh
echo "\$*" >> "$TMP/gpg.log"
exec "$REAL_GPG" --batch --pinentry-mode loopback --passphrase test-pass "\$@"
STUB
chmod +x "$TMP/bin/gpg"

# run [args...] — runs the script; sets RC and LOG
run() {
  LOG="$(cd "$WORK" && HOME="$FAKE_HOME" TMPDIR="$TMP/tmpdir" PATH="${RUN_PATH:-$TMP/bin:$PATH}" \
    "$BASH" "$EXPORT" "$@" 2>&1 </dev/null)"
  RC=$?
}
decrypt()  { "$REAL_GPG" --batch --quiet --pinentry-mode loopback --passphrase test-pass -d "$1" 2>/dev/null; }
entries()  { decrypt "$1" | tar -tf - | sed 's|^\./||' | sort | tr '\n' ' '; }
mode()     { stat -f '%Lp' "$1" 2>/dev/null || stat -c '%a' "$1"; }
absent()   { [ ! -e "$1" ] && [ ! -L "$1" ]; }
partials() { find "$OUT" -name '*.partial.*' | wc -l | tr -d ' '; }
# refused <label> <output that must not appear> <args...>
refused()  {
  local label="$1" out="$2"; shift 2
  run "$@"
  eq "$label: exit 1" "$RC" "1"
  check "$label: no output" absent "$out"
}

if [ ! -f "$EXPORT" ]; then fail "scripts/ssh-export.sh exists"; echo "  passed: 0  failed: 1"; exit 1; fi

# ════════════════════════════════════════════════
section "round trip"
: > "$TMP/gpg.log"
run -o "$OUT/a.tar.gpg" id_test
eq "exit 0" "$RC" "0"
eq "holds only the key and its .pub" "$(entries "$OUT/a.tar.gpg")" "id_test id_test.pub "
mkdir "$TMP/x"; decrypt "$OUT/a.tar.gpg" | tar -xf - -C "$TMP/x"
check "private key is identical" cmp "$SSH/id_test" "$TMP/x/id_test"
check "public key is identical" cmp "$SSH/id_test.pub" "$TMP/x/id_test.pub"
eq "output is owner-only" "$(mode "$OUT/a.tar.gpg")" "600"
for want in '--symmetric' '--cipher-algo AES256' '--no-symkey-cache'; do
  check "gpg is called with $want" grep -qF -- "$want" "$TMP/gpg.log"
done
eq "nothing else in the output folder" "$(ls -A "$OUT")" "a.tar.gpg"
eq "nothing left in TMPDIR" "$(ls -A "$TMP/tmpdir")" ""
eq "nothing written to the working folder" "$(ls -A "$WORK")" ""

# ════════════════════════════════════════════════
section "selection"
mkdir -p "$TMP/dir with space"; mkkey "$TMP/dir with space/work key"
run -o "$OUT/b.gpg" id_other "$TMP/dir with space/work key"
eq "two folders and spaces: exit 0" "$RC" "0"
eq "both keys, nothing else" "$(entries "$OUT/b.gpg")" "id_other id_other.pub work key work key.pub "
mkkey "$SSH/./-dash"
run -o "$OUT/c.gpg" -- -dash
eq "leading dash: exit 0" "$RC" "0"
eq "leading dash: entries" "$(entries "$OUT/c.gpg")" "-dash -dash.pub "
run -o "$OUT/d.gpg" id_test.pub
eq "naming a .pub exports only it" "$(entries "$OUT/d.gpg")" "id_test.pub "
run -o "$OUT/e.gpg" id_test id_test.pub
eq "same file named twice is stored once" "$(entries "$OUT/e.gpg")" "id_test id_test.pub "
mkkey "$SSH/id_linkedpub"; rm "$SSH/id_linkedpub.pub"; ln -s "$SSH/id_test.pub" "$SSH/id_linkedpub.pub"
run -o "$OUT/g.gpg" id_linkedpub
eq "symlinked .pub beside a key: exit 0" "$RC" "0"
eq "symlinked .pub beside a key: only the key" "$(entries "$OUT/g.gpg")" "id_linkedpub "
check "symlinked .pub beside a key: says it was skipped" grep -q 'skipped' <<<"$LOG"

# an exported CDPATH must not change which folders are used
mkdir -p "$TMP/cdpath/keys" "$TMP/cdpath/sub" "$WORK/keys" "$WORK/sub"
mkkey "$WORK/keys/id_cd"
export CDPATH="$TMP/cdpath"
run -o sub/cd.gpg keys/id_cd
unset CDPATH
eq "CDPATH set: exit 0" "$RC" "0"
eq "CDPATH set: the right key" "$(entries "$WORK/sub/cd.gpg")" "id_cd id_cd.pub "
rm -rf "$WORK/keys" "$WORK/sub" "$TMP/cdpath"

# the real name appears only once the archive is complete
mkdir "$TMP/spygpg"
cat > "$TMP/spygpg/gpg" <<STUB
#!/bin/sh
ls -A "$OUT" > "$TMP/spy.log"
exec "$TMP/bin/gpg" "\$@"
STUB
chmod +x "$TMP/spygpg/gpg"
RUN_PATH="$TMP/spygpg:$PATH" run -o "$OUT/h.gpg" id_test
eq "written under another name first: exit 0" "$RC" "0"
eq "written under another name first: real name absent while writing" "$(grep -cx h.gpg "$TMP/spy.log")" "0"
eq "written under another name first: partial name used" "$(grep -c '^\.h\.gpg\.partial\.' "$TMP/spy.log")" "1"
eq "written under another name first: nothing else left" "$(partials)" "0"

# a folder, or a link to one, taking the name mid-export must not swallow the archive
mkdir "$TMP/racegpg" "$TMP/elsewhere"
for kind in folder link; do
  case "$kind" in
    folder) make="mkdir \"$OUT/race-$kind\""; target="$OUT/race-$kind" ;;
    link)   make="ln -s \"$TMP/elsewhere\" \"$OUT/race-$kind\""; target="$TMP/elsewhere" ;;
  esac
  printf '#!/bin/sh\n%s\nexec "%s" "$@"\n' "$make" "$TMP/bin/gpg" > "$TMP/racegpg/gpg"
  chmod +x "$TMP/racegpg/gpg"
  RUN_PATH="$TMP/racegpg:$PATH" run -o "$OUT/race-$kind" id_test
  eq "$kind takes the name: exit 1" "$RC" "1"
  eq "$kind takes the name: nothing put inside" "$(ls -A "$target" | wc -l | tr -d ' ')" "0"
  eq "$kind takes the name: no partial left" "$(partials)" "0"
  rm -rf "$OUT/race-$kind"
done

# ════════════════════════════════════════════════
section "bad keys"
refused "missing key" "$OUT/n1" -o "$OUT/n1" id_nope
refused "one good, one missing" "$OUT/n2" -o "$OUT/n2" id_test id_nope
ln -s "$SSH/id_test" "$SSH/id_link"
refused "symlinked key" "$OUT/n3" -o "$OUT/n3" id_link
mkkey "$SSH/id_publink"; ln -sf "$SSH/id_test.pub" "$SSH/id_publink.pub"
refused "symlinked .pub named directly" "$OUT/n4" -o "$OUT/n4" id_publink.pub
mkdir "$SSH/adir"
refused "directory as key" "$OUT/n5" -o "$OUT/n5" adir
mkkey "$SSH/id_locked"; chmod 000 "$SSH/id_locked"
refused "unreadable key" "$OUT/n6" -o "$OUT/n6" id_locked
mkdir "$TMP/second"; mkkey "$TMP/second/id_test"
refused "two keys with one name" "$OUT/n7" -o "$OUT/n7" "$SSH/id_test" "$TMP/second/id_test"

# macOS disks ignore case by default: unpacking would keep only one of these
mkdir -p "$TMP/case1" "$TMP/case2"; mkkey "$TMP/case1/id_Work"; mkkey "$TMP/case2/id_work"
refused "names differing only in case" "$OUT/n8" -o "$OUT/n8" "$TMP/case1/id_Work" "$TMP/case2/id_work"

# ════════════════════════════════════════════════
section "bad output paths"
echo keep > "$OUT/existing"
run -o "$OUT/existing" id_test
eq "existing output: exit 1" "$RC" "1"
eq "existing output: untouched" "$(cat "$OUT/existing")" "keep"
ln -s "$TMP/target" "$OUT/dangling"
run -o "$OUT/dangling" id_test
eq "dangling link: exit 1" "$RC" "1"
check "dangling link: target not created" absent "$TMP/target"
check "dangling link: link kept" test -L "$OUT/dangling"
refused "missing folder" "$TMP/nodir/x" -o "$TMP/nodir/x" id_test
refused "trailing slash" "$OUT/slash" -o "$OUT/slash/" id_test
mkdir -p "$TMP/repo/.git" "$TMP/repo/sub/deep" "$TMP/wt/sub"
echo "gitdir: /somewhere" > "$TMP/wt/.git"
refused "repo root" "$TMP/repo/x" -o "$TMP/repo/x" id_test
refused "nested in repo" "$TMP/repo/sub/deep/x" -o "$TMP/repo/sub/deep/x" id_test
refused "inside .git" "$TMP/repo/.git/x" -o "$TMP/repo/.git/x" id_test
refused "worktree" "$TMP/wt/sub/x" -o "$TMP/wt/sub/x" id_test
ln -s "$TMP/repo/sub" "$TMP/sneaky"
refused "symlink into a repo" "$TMP/repo/sub/y" -o "$TMP/sneaky/y" id_test

# ════════════════════════════════════════════════
section "failures leave nothing behind"
mkdir "$TMP/badgpg" "$TMP/badtar"
printf '#!/bin/sh\nprintf partial\ncat >/dev/null\nexit 1\n' > "$TMP/badgpg/gpg"
printf '#!/bin/sh\nprintf partial\nexit 1\n' > "$TMP/badtar/tar"
chmod +x "$TMP/badgpg/gpg" "$TMP/badtar/tar"
RUN_PATH="$TMP/badgpg:$PATH" refused "gpg fails" "$OUT/f1" -o "$OUT/f1" id_test
RUN_PATH="$TMP/badtar:$TMP/bin:$PATH" refused "tar fails" "$OUT/f2" -o "$OUT/f2" id_test
eq "failures leave no partial file" "$(partials)" "0"
mkdir "$TMP/nogpg"
for t in bash dirname basename tar tty rm tr; do ln -s "$(command -v "$t")" "$TMP/nogpg/$t"; done
RUN_PATH="$TMP/nogpg" refused "no gpg" "$OUT/f3" -o "$OUT/f3" id_test
check "no gpg: message names gnupg" grep -q gnupg <<<"$LOG"

# ════════════════════════════════════════════════
section "usage"
run
eq "no arguments: exit 2" "$RC" "2"
check "no arguments: lists keys" grep -qx '  id_test' <<<"$LOG"
run -h;                     eq "-h: exit 0" "$RC" "0"
run --help;                 eq "--help: exit 0" "$RC" "0"
run -o;                     eq "-o without value: exit 2" "$RC" "2"
run -o "$OUT/u1";           eq "no key: exit 2" "$RC" "2"
run id_test;                eq "no -o: exit 2" "$RC" "2"
run --bogus -o "$OUT/u2" id_test; eq "unknown option: exit 2" "$RC" "2"

# ════════════════════════════════════════════════
section "run by hand only"
callers="$(cd "$REPO_ROOT" && git ls-files -co --exclude-standard '*.sh' \
  | grep -vxE 'scripts/ssh-export\.sh|tests/test-ssh-export\.sh|tests/test-migration-doc\.sh|test\.sh' \
  | while IFS= read -r f; do [ -f "$f" ] && grep -l 'ssh-export' "$f"; done)"
eq "no other script mentions ssh-export" "$callers" ""

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
