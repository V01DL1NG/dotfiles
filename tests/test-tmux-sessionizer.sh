#!/usr/bin/env bash
# test-tmux-sessionizer.sh — unit tests for scripts/tmux-sessionizer.sh
# Uses stub tmux / zoxide / fzf binaries on PATH; never touches a real tmux server.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
SUT="$REPO_ROOT/scripts/tmux-sessionizer.sh"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

STUB="$(mktemp -d)"
trap 'rm -rf "$STUB"' EXIT
mkdir -p "$STUB/full" "$STUB/nozoxide" "$STUB/nosessions" "$STUB/cancel" "$STUB/pick" "$STUB/exists" "$STUB/proj/my.app"
LOG="$STUB/tmux.log"
BASE="/usr/bin:/bin"

# tmux stub: logs every call; lists two sessions; has-session always "missing"
cat > "$STUB/full/tmux" <<STUBEOF
#!/bin/sh
echo "\$*" >> "$LOG"
case "\$1" in
  list-sessions) printf 'work\ndotfiles\n' ;;
  has-session)   exit 1 ;;
esac
exit 0
STUBEOF
cat > "$STUB/full/zoxide" <<STUBEOF
#!/bin/sh
printf '%s\n' "$STUB/proj/my.app" "/no/such/dir"
STUBEOF
chmod +x "$STUB/full/tmux" "$STUB/full/zoxide"

cp "$STUB/full/tmux" "$STUB/nozoxide/tmux"

printf '#!/bin/sh\n[ "$1" = "list-sessions" ] && exit 1\nexit 0\n' > "$STUB/nosessions/tmux"
cp "$STUB/full/zoxide" "$STUB/nosessions/zoxide"
chmod +x "$STUB/nosessions/tmux"

# fzf stubs: "cancel" behaves like Esc; "pick" selects the first dir line
cp "$STUB/full/tmux" "$STUB/full/zoxide" "$STUB/cancel/"
cp "$STUB/full/tmux" "$STUB/full/zoxide" "$STUB/pick/"
printf '#!/bin/sh\ncat >/dev/null\nexit 130\n' > "$STUB/cancel/fzf"
printf '#!/bin/sh\ngrep "^dir" | head -1\n' > "$STUB/pick/fzf"
chmod +x "$STUB/cancel/fzf" "$STUB/pick/fzf"

# "exists": like "pick", but tmux reports the session as already existing
cp "$STUB/pick/zoxide" "$STUB/pick/fzf" "$STUB/exists/"
sed 's/has-session)   exit 1 ;;/has-session)   exit 0 ;;/' "$STUB/full/tmux" > "$STUB/exists/tmux"
chmod +x "$STUB/exists/tmux"

run() { # run <stubdir> [args…] — runs the SUT with only stubs + system tools on PATH
  local dir="$1"; shift
  env -u TMUX PATH="$STUB/$dir:$BASE" bash "$SUT" "$@"
}

# ── --name ────────────────────────────────────────────────────────────────────
section "--name: session name sanitising"

[ "$(run full --name /Users/me/code/dotfiles)" = "dotfiles" ] \
  && pass "plain directory keeps its basename" || fail "plain directory name wrong"
[ "$(run full --name /Users/me/my.app)" = "my_app" ] \
  && pass "dots become underscores" || fail "dots not replaced"
[ "$(run full --name '/srv/a:b')" = "a_b" ] \
  && pass "colons become underscores" || fail "colons not replaced"
[ "$(run full --name '/Users/me/my project')" = "my project" ] \
  && pass "spaces are preserved" || fail "spaces mangled"
[ "$(run full --name /)" = "root" ] \
  && pass "/ maps to root" || fail "/ not mapped to root"
[ "$(run full --name "$(printf '/x/a\tb')")" = "a_b" ] \
  && pass "control characters become underscores" || fail "control characters not replaced"

# ── --list ────────────────────────────────────────────────────────────────────
section "--list: candidates"

out="$(run full --list)"
[ "$(echo "$out" | head -1)" = "$(printf 'session\twork')" ] \
  && pass "sessions are listed first" || fail "first line is not a session: $(echo "$out" | head -1)"
echo "$out" | grep -q "$(printf 'dir\t%s' "$STUB/proj/my.app")" \
  && pass "zoxide directories are listed" || fail "zoxide directory missing"

out="$(run nosessions --list)"; rc=$?
if [ "$rc" -eq 0 ] && echo "$out" | grep -q "^dir" && ! echo "$out" | grep -q "^session"; then
  pass "no tmux server: directories only, exit 0"
else
  fail "no tmux server: unexpected output or exit ($rc)"
fi

# ── missing tools ─────────────────────────────────────────────────────────────
section "missing tools"

if err="$(run nozoxide --list 2>&1)"; then
  fail "missing zoxide: should exit non-zero"
else
  echo "$err" | grep -q "zoxide not found" \
    && pass "missing zoxide: exits non-zero and names it" || fail "missing zoxide: message wrong: $err"
fi

if err="$(run nosuchdir --list 2>&1)"; then
  fail "missing tmux: should exit non-zero"
else
  echo "$err" | grep -q "tmux not found" \
    && pass "missing tmux: exits non-zero and names it" || fail "missing tmux: message wrong: $err"
fi

# ── picker ────────────────────────────────────────────────────────────────────
section "picker"

: > "$LOG"
if run cancel >/dev/null 2>&1 && ! grep -qE '^(new-session|switch-client|attach-session)' "$LOG"; then
  pass "Esc in fzf: exit 0, nothing created or switched"
else
  fail "Esc in fzf: created/switched something or exited non-zero"
fi

: > "$LOG"
run pick >/dev/null 2>&1 || true
if grep -q "^new-session -d -s my_app -c $STUB/proj/my.app" "$LOG" \
   && grep -q "^attach-session -t =my_app" "$LOG"; then
  pass "picked directory: session created in it, then attached"
else
  fail "picked directory: wrong tmux calls: $(cat "$LOG")"
fi

: > "$LOG"
run exists >/dev/null 2>&1 || true
if ! grep -q "^new-session" "$LOG" && grep -q "^attach-session -t =my_app" "$LOG"; then
  pass "same-named session already exists: reused, not duplicated"
else
  fail "existing session: wrong tmux calls: $(cat "$LOG")"
fi

: > "$LOG"
TMUX="/tmp/fake,1,0" PATH="$STUB/pick:$BASE" bash "$SUT" >/dev/null 2>&1 || true
if grep -q "^switch-client -t =my_app" "$LOG" && ! grep -q "^attach-session" "$LOG"; then
  pass "inside tmux: switches client instead of attaching"
else
  fail "inside tmux: wrong tmux calls: $(cat "$LOG")"
fi

: > "$LOG"
if err="$(run full /no/such/dir 2>&1)"; then
  fail "stale directory: should exit non-zero"
else
  if echo "$err" | grep -q "not a directory" && ! grep -q "^new-session" "$LOG"; then
    pass "stale directory: clear message, no session created"
  else
    fail "stale directory: wrong behaviour: $err"
  fi
fi

# ── real tmux ─────────────────────────────────────────────────────────────────
# tmux format-expands the -s and -c arguments of new-session: "#D" is a format
# and "#(cmd)" runs a command. Directory names must reach tmux escaped. This
# section uses a real tmux on a private socket, because a stub cannot show it.
section "real tmux: directory names containing #"

if ! REAL_TMUX="$(command -v tmux)"; then
  echo "  ! tmux not installed — skipping"
else
  RT_SOCK="szr-test-$$"
  HASHDIR="$STUB/proj/C#Demo"
  mkdir -p "$STUB/real" "$HASHDIR"
  printf '#!/bin/sh\nexec "%s" -L "%s" -f /dev/null "$@"\n' "$REAL_TMUX" "$RT_SOCK" > "$STUB/real/tmux"
  chmod +x "$STUB/real/tmux"
  rt() { "$STUB/real/tmux" "$@" 2>/dev/null || true; }

  # attach fails without a terminal; the session is still created
  env -u TMUX PATH="$STUB/real:$BASE" bash "$SUT" "$HASHDIR" >/dev/null 2>&1 || true

  if [ "$(rt list-sessions -F '#{session_name}')" = 'C#Demo' ]; then
    pass "session is named literally C#Demo"
  else
    fail "session name was format-expanded: $(rt list-sessions -F '#{session_name}')"
  fi

  case "$(rt list-sessions -F '#{session_path}')" in
    */proj/C#Demo) pass "session starts in the picked directory" ;;
    *)             fail "session directory was format-expanded: $(rt list-sessions -F '#{session_path}')" ;;
  esac

  env -u TMUX PATH="$STUB/real:$BASE" bash "$SUT" "$HASHDIR" >/dev/null 2>&1 || true
  if [ "$(rt list-sessions -F '#{session_name}' | wc -l | tr -d ' ')" = "1" ]; then
    pass "picking it again reuses the session"
  else
    fail "second pick created another session: $(rt list-sessions -F '#{session_name}')"
  fi

  rt kill-server
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
echo ""

[ "$FAIL" -eq 0 ]
