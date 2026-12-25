#!/usr/bin/env bash
# test-role-keys.sh — tests for roles/keys.zsh
# Sources the role in a bare zsh (-f) with stub docker / brew / fzf on PATH.
# Never runs real docker, brew or kill.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
ROLE="$REPO_ROOT/roles/keys.zsh"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

if ! command -v zsh >/dev/null 2>&1; then
  echo "Skipping keys role tests (zsh not installed)"
  exit 0
fi

STUB="$(mktemp -d)"
trap 'rm -rf "$STUB"' EXIT
mkdir -p "$STUB/pick" "$STUB/cancel" "$STUB/nofzf" "$STUB/home/.tmux"
LOG="$STUB/calls.log"
BASE="/usr/bin:/bin"

# docker stub: `ps` lists two containers (one name with a dot), everything is logged
cat > "$STUB/pick/docker" <<STUBEOF
#!/bin/sh
echo "docker \$*" >> "$LOG"
[ "\$1" = "ps" ] && printf 'sweetdot-app-1\tnode:20\tUp 2 hours\nmy.db_1\tpostgres:16\tUp 2 hours\n'
exit 0
STUBEOF
# brew stub: two formulae, one cask
cat > "$STUB/pick/brew" <<STUBEOF
#!/bin/sh
echo "brew \$*" >> "$LOG"
case "\$1" in
  formulae|leaves) printf 'ripgrep\njq\n' ;;
  casks)           printf 'ghostty\n' ;;
  list)            printf 'ghostty\n' ;;
esac
exit 0
STUBEOF
# fzf stubs: "pick" selects the first line, "cancel" behaves like Esc
printf '#!/bin/sh\nhead -1\n' > "$STUB/pick/fzf"
chmod +x "$STUB/pick/docker" "$STUB/pick/brew" "$STUB/pick/fzf"

cp "$STUB/pick/docker" "$STUB/pick/brew" "$STUB/cancel/"
printf '#!/bin/sh\ncat >/dev/null\nexit 130\n' > "$STUB/cancel/fzf"
chmod +x "$STUB/cancel/fzf"

cp "$STUB/pick/docker" "$STUB/pick/brew" "$STUB/nofzf/"

# run_zsh <stubdir> <zsh code> — source the role, then run the code.
# `kill` is replaced by a logging function so no real process is signalled.
run_zsh() {
  local dir="$1" code="$2"
  # your own editor settings must not reach the shell under test
  env -u EDITOR -u VISUAL HOME="$STUB/home" PATH="$STUB/$dir:$BASE" zsh -f -c "
    source '$ROLE'
    kill() { echo \"kill \$*\" >> '$LOG' }
    $code
  "
}

# ── Syntax ────────────────────────────────────────────────────────────────────
section "syntax"

if zsh -n "$ROLE" 2>/dev/null; then pass "zsh -n roles/keys.zsh"; else fail "zsh -n roles/keys.zsh — syntax error"; fi

if err="$(run_zsh pick 'true' 2>&1)" && [ -z "$err" ]; then
  pass "sources cleanly in a bare zsh"
else
  fail "sourcing printed errors: $err"
fi

# ── dex / dlog ────────────────────────────────────────────────────────────────
section "dex / dlog"

: > "$LOG"; run_zsh pick 'dex' >/dev/null 2>&1 || true
if grep -q "^docker exec -it sweetdot-app-1 sh -c " "$LOG"; then
  pass "dex: execs a shell in the picked container"
else
  fail "dex: wrong docker call: $(cat "$LOG")"
fi

: > "$LOG"; run_zsh pick 'dex ls -la /app' >/dev/null 2>&1 || true
if grep -q "^docker exec -it sweetdot-app-1 ls -la /app$" "$LOG"; then
  pass "dex <cmd>: runs the given command instead of a shell"
else
  fail "dex <cmd>: wrong docker call: $(cat "$LOG")"
fi

: > "$LOG"; run_zsh pick 'dlog' >/dev/null 2>&1 || true
if grep -q "^docker ps -a " "$LOG" && grep -q "^docker logs -f --tail 200 sweetdot-app-1$" "$LOG"; then
  pass "dlog: lists stopped containers too, follows last 200 lines"
else
  fail "dlog: wrong docker calls: $(cat "$LOG")"
fi

: > "$LOG"
if run_zsh cancel 'dex; print "rc=$?"' 2>/dev/null | grep -q "^rc=0$" && ! grep -q "^docker exec" "$LOG"; then
  pass "dex: Esc in fzf does nothing and returns 0"
else
  fail "dex: Esc in fzf ran docker exec or returned non-zero"
fi

# ── bi / bu ───────────────────────────────────────────────────────────────────
section "bi / bu"

: > "$LOG"; run_zsh pick 'bi' >/dev/null 2>&1 || true
if grep -q "^brew install ripgrep$" "$LOG"; then pass "bi: installs the selection"; else fail "bi: wrong brew call: $(cat "$LOG")"; fi

: > "$LOG"; run_zsh pick 'bu' >/dev/null 2>&1 || true
if grep -q "^brew uninstall ripgrep$" "$LOG"; then pass "bu: uninstalls the selection"; else fail "bu: wrong brew call: $(cat "$LOG")"; fi

: > "$LOG"; run_zsh cancel 'bi; bu' >/dev/null 2>&1 || true
if grep -qE "^brew (install|uninstall)" "$LOG"; then
  fail "bi/bu: Esc in fzf still ran brew install/uninstall"
else
  pass "bi/bu: Esc in fzf installs and removes nothing"
fi

# ── fkill ─────────────────────────────────────────────────────────────────────
section "fkill"

: > "$LOG"; run_zsh pick 'fkill' >/dev/null 2>&1 || true
if grep -qE "^kill -TERM [0-9]+$" "$LOG"; then pass "fkill: sends TERM to the picked pid"; else fail "fkill: wrong kill call: $(cat "$LOG")"; fi

: > "$LOG"; run_zsh pick 'fkill -9' >/dev/null 2>&1 || true
if grep -qE "^kill -9 [0-9]+$" "$LOG"; then pass "fkill -9: passes the signal through"; else fail "fkill -9: wrong kill call: $(cat "$LOG")"; fi

: > "$LOG"; run_zsh cancel 'fkill' >/dev/null 2>&1 || true
if grep -q "^kill" "$LOG"; then fail "fkill: Esc in fzf still killed something"; else pass "fkill: Esc in fzf kills nothing"; fi

# ── missing tools ─────────────────────────────────────────────────────────────
section "missing tools"

for fn in dex dlog bi bu fkill; do
  : > "$LOG"
  out="$(run_zsh nofzf "$fn; print \"rc=\$?\"" 2>&1 || true)"
  if echo "$out" | grep -q "keys: fzf not found" && echo "$out" | grep -q "^rc=1$" \
     && ! grep -qE "^(docker (exec|logs)|brew (install|uninstall)|kill)" "$LOG"; then
    pass "$fn: without fzf prints what is missing, returns 1, runs nothing"
  else
    fail "$fn: without fzf misbehaved: $out"
  fi
done

out="$(run_zsh pick 't; print "rc=$?"' 2>&1 || true)"
if echo "$out" | grep -q "tmux-sessionizer.sh not found" && echo "$out" | grep -q "^rc=1$"; then
  pass "t: sessionizer not installed → clear message, returns 1"
else
  fail "t: wrong behaviour without sessionizer: $out"
fi

# ── aliases and editor ────────────────────────────────────────────────────────
section "aliases"

out="$(run_zsh pick 'alias dc; alias reload' 2>&1 || true)"
if echo "$out" | grep -q "dc='docker compose'" && echo "$out" | grep -q "reload='exec zsh'"; then
  pass "dc and reload aliases defined"
else
  fail "aliases missing: $out"
fi

out="$(run_zsh pick 'print "EDITOR=${EDITOR:-unset}"' 2>&1 || true)"
if echo "$out" | grep -q "^EDITOR=unset$"; then
  pass "EDITOR left alone when nvim is not installed"
else
  fail "EDITOR set without nvim on PATH: $out"
fi

# ── role.sh round trip ────────────────────────────────────────────────────────
section "role.sh apply / remove"

RH="$STUB/rolehome"; mkdir -p "$RH"
# two consecutive blank lines on purpose: removal must not reformat the file
printf '# base\n\n\nalias x=y\n' > "$RH/.zshrc"
cp "$RH/.zshrc" "$STUB/zshrc.orig"

HOME="$RH" bash "$REPO_ROOT/role.sh" apply keys >/dev/null 2>&1 || true
if grep -q '^# <<< role:keys >>>$' "$RH/.zshrc" && zsh -n "$RH/.zshrc" 2>/dev/null; then
  pass "apply: block appended and ~/.zshrc still parses"
else
  fail "apply: block missing or ~/.zshrc no longer parses"
fi

HOME="$RH" bash "$REPO_ROOT/role.sh" apply keys >/dev/null 2>&1 || true
if [ "$(grep -c '^# <<< role:keys >>>$' "$RH/.zshrc")" = "1" ]; then
  pass "apply twice: block is not duplicated"
else
  fail "apply twice: block duplicated"
fi

HOME="$RH" bash "$REPO_ROOT/role.sh" remove keys >/dev/null 2>&1 || true
if cmp -s "$RH/.zshrc" "$STUB/zshrc.orig"; then
  pass "remove: ~/.zshrc is byte-for-byte what it was before apply"
else
  fail "remove: ~/.zshrc differs from the original: $(diff "$STUB/zshrc.orig" "$RH/.zshrc" | head -5)"
fi

# the user keeps editing ~/.zshrc after applying the role
HOME="$RH" bash "$REPO_ROOT/role.sh" apply keys >/dev/null 2>&1 || true
printf 'export FOO=1\n' >> "$RH/.zshrc"
{ cat "$STUB/zshrc.orig"; printf 'export FOO=1\n'; } > "$STUB/zshrc.edited"
HOME="$RH" bash "$REPO_ROOT/role.sh" remove keys >/dev/null 2>&1 || true
if cmp -s "$RH/.zshrc" "$STUB/zshrc.edited"; then
  pass "remove after later edits: only the role block is taken out"
else
  fail "remove after later edits: file differs: $(diff "$STUB/zshrc.edited" "$RH/.zshrc" | head -5)"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
echo ""

[ "$FAIL" -eq 0 ]
