#!/usr/bin/env bash
# test-tmux-command-box.sh — tests for scripts/tmux-command-box.sh
# Everything runs against a private tmux server (its own socket); the user's
# tmux server, history and config are never touched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
SUT="$REPO_ROOT/scripts/tmux-command-box.sh"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

if ! REAL_TMUX="$(command -v tmux)"; then
  echo "Skipping command box tests (tmux not installed)"
  exit 0
fi

TMP="$(mktemp -d)"
SOCK="cmdbox-test-$$"
mkdir -p "$TMP/bin" "$TMP/home/.tmux" "$TMP/state"
# every `tmux` the script (or the key binding) runs lands on the private server
printf '#!/bin/sh\nexec "%s" -L "%s" "$@"\n' "$REAL_TMUX" "$SOCK" > "$TMP/bin/tmux"
chmod +x "$TMP/bin/tmux"
ln -s "$SUT" "$TMP/home/.tmux/tmux-command-box.sh"

T() { "$TMP/bin/tmux" "$@"; }
cleanup() { T kill-server 2>/dev/null || true; rm -rf "$TMP"; }
trap cleanup EXIT

# box <pane> — run the script the way the popup does, with stdin as the keyboard
box() {
  HOME="$TMP/home" XDG_STATE_HOME="$TMP/state" PATH="$TMP/bin:$PATH" bash "$SUT" "$@"
}
HIST="$TMP/state/tmux-command-box/history"

HOME="$TMP/home" PATH="$TMP/bin:$PATH" "$REAL_TMUX" -L "$SOCK" -f /dev/null \
  new-session -d -s box -x 120 -y 40 'sleep 600'
T split-window -h -t box 'sleep 600'
T split-window -v -t box 'sleep 600'
P1="$(T list-panes -t box -F '#{pane_id}' | sed -n 1p)"
P2="$(T list-panes -t box -F '#{pane_id}' | sed -n 2p)"

# ── running commands ──────────────────────────────────────────────────────────
section "running commands"

echo 'rename-window built' | box "$P2" >/dev/null 2>&1 || true
if [ "$(T display -p -t box '#{window_name}')" = "built" ]; then
  pass "runs the typed command"
else
  fail "typed command did not run (window is '$(T display -p -t box '#{window_name}')')"
fi

echo 'rename-window one ; set -g @cmdbox yes' | box "$P2" >/dev/null 2>&1 || true
if [ "$(T display -p -t box '#{window_name}')" = "one" ] && [ "$(T show -gv @cmdbox)" = "yes" ]; then
  pass "runs several commands separated by ;"
else
  fail "command sequence did not run completely"
fi

# the third pane is the active one; the command must land on the pane passed in
echo 'kill-pane' | box "$P1" >/dev/null 2>&1 || true
if ! T list-panes -t box -F '#{pane_id}' | grep -qx "$P1" && [ "$(T list-panes -t box | wc -l | tr -d ' ')" = "2" ]; then
  pass "command targets the pane the box was opened from"
else
  fail "command hit the wrong pane: $(T list-panes -t box -F '#{pane_id}' | tr '\n' ' ')"
fi

# ── doing nothing ─────────────────────────────────────────────────────────────
section "cancelling"

T rename-window -t box untouched
if printf '\n' | box "$P2" >/dev/null 2>&1 && [ "$(T display -p -t box '#{window_name}')" = "untouched" ]; then
  pass "empty line: exit 0, nothing runs"
else
  fail "empty line ran something or exited non-zero"
fi

if box "$P2" </dev/null >/dev/null 2>&1; then
  pass "end of input (Esc / Ctrl-D): exit 0"
else
  fail "end of input exited non-zero"
fi

# ── errors and output ─────────────────────────────────────────────────────────
section "errors and output"

out="$(echo 'no-such-command' | box "$P2" 2>&1 || true)"
if echo "$out" | grep -q "unknown command: no-such-command"; then
  pass "a bad command shows tmux's error in the box"
else
  fail "bad command: error not shown: $out"
fi

echo 'list-sessions' | box "$P2" >/dev/null 2>&1 || true
sleep 0.5
if [ "$(T display -p -t "$P2" '#{pane_mode}')" = "view-mode" ] \
   && T capture-pane -p -M -t "$P2" | grep -q '^box: 1 windows'; then
  pass "command output is shown in the pane, like the built-in prompt"
else
  fail "command output was not shown (pane mode: '$(T display -p -t "$P2" '#{pane_mode}')')"
fi
T send-keys -t "$P2" -X cancel 2>/dev/null || true

# ── history ───────────────────────────────────────────────────────────────────
section "history"

if [ -f "$HIST" ] && grep -qx 'rename-window built' "$HIST" && grep -qx 'list-sessions' "$HIST"; then
  pass "commands are remembered for the up arrow"
else
  fail "history file missing or incomplete: $(cat "$HIST" 2>/dev/null | tr '\n' '|')"
fi

echo 'list-sessions' | box "$P2" >/dev/null 2>&1 || true
T send-keys -t "$P2" -X cancel 2>/dev/null || true
if [ "$(grep -cx 'list-sessions' "$HIST")" = "1" ]; then
  pass "repeating the last command does not duplicate it"
else
  fail "history has duplicates: $(grep -cx 'list-sessions' "$HIST")"
fi

# ── temporary files ───────────────────────────────────────────────────────────
section "temporary files"

STATE_DIR="$TMP/state/tmux-command-box"
sleep 0.3
if [ "$(ls -A "$STATE_DIR" | tr '\n' ' ')" = "history " ]; then
  pass "no temporary files left behind"
else
  fail "temporary files left behind: $(ls -A "$STATE_DIR" | tr '\n' ' ')"
fi

# Scratch files must live in the private state directory, never in a shared
# temp directory where another user could pre-create or read them.
SHARED="$TMP/shared-tmp"; mkdir -p "$SHARED"; chmod 1777 "$SHARED"
: > "$TMP/mktemp.log"
cat > "$TMP/bin/mktemp" <<STUBEOF
#!/bin/sh
echo "\$*" >> "$TMP/mktemp.log"
exec /usr/bin/mktemp "\$@"
STUBEOF
chmod +x "$TMP/bin/mktemp"
echo 'list-sessions' | TMPDIR="$SHARED" box "$P2" >/dev/null 2>&1 || true
T send-keys -t "$P2" -X cancel 2>/dev/null || true
rm -f "$TMP/bin/mktemp"
if [ -s "$TMP/mktemp.log" ] && ! grep -q "$SHARED" "$TMP/mktemp.log" && grep -q "$STATE_DIR/" "$TMP/mktemp.log"; then
  pass "scratch files are created in the private state directory, not in TMPDIR"
else
  fail "scratch file created outside the state directory: $(cat "$TMP/mktemp.log")"
fi

case "$(ls -ld "$STATE_DIR")" in
  drwx------*) pass "state directory is private (0700)" ;;
  *)           fail "state directory is not private: $(ls -ld "$STATE_DIR")" ;;
esac

# A path with a quote, a space and tmux format characters must not break the
# hand-off of the output file to tmux.
ODD="$TMP/od'd #D dir"
mkdir -p "$ODD"
echo 'list-sessions' | XDG_STATE_HOME="$ODD" TMPDIR="$ODD" box "$P2" >/dev/null 2>&1 || true
sleep 0.5
if [ "$(T display -p -t "$P2" '#{pane_mode}')" = "view-mode" ] \
   && T capture-pane -p -M -t "$P2" | grep -q '^box: 1 windows' \
   && [ -z "$(find "$ODD" -type f ! -name history)" ]; then
  pass "output still shown, and cleaned up, when the path has quotes, spaces and #"
else
  fail "odd path broke the output hand-off (mode '$(T display -p -t "$P2" '#{pane_mode}')', left: $(find "$ODD" -type f ! -name history | tr '\n' ' '))"
fi
T send-keys -t "$P2" -X cancel 2>/dev/null || true

# ── the real key binding, through a simulated terminal ────────────────────────
section "Ctrl+a : binding (simulated terminal)"

if ! command -v python3 >/dev/null 2>&1; then
  echo "  ! python3 not installed — skipping"
else
  CONF="$TMP/tmux.conf"
  # everything above the plugin section: no TPM, no network, no session restore
  sed '/^# Plugins (TPM)/,$d' "$REPO_ROOT/config/tmux.conf" > "$CONF"
  T kill-server 2>/dev/null || true
  result="$(HOME="$TMP/home" XDG_STATE_HOME="$TMP/state" PATH="$TMP/bin:$PATH" \
    python3 - "$REAL_TMUX" "$SOCK" "$CONF" <<'PY' 2>&1 || true
import os, pty, select, subprocess, sys, time
real, sock, conf = sys.argv[1:4]
def T(*a):
    return subprocess.run([real, "-L", sock, *a], capture_output=True, text=True).stdout.strip()
T("-f", "/dev/null", "new-session", "-d", "-s", "box", "-x", "120", "-y", "40", "sleep 600")
T("split-window", "-h", "-t", "box", "sleep 600")
T("source-file", conf)
pid, fd = pty.fork()
if pid == 0:
    os.environ["TERM"] = "xterm-256color"
    os.execv(real, [real, "-L", sock, "attach", "-t", "box"])
def drain(t):
    end = time.time() + t
    while time.time() < end:
        if select.select([fd], [], [], 0.1)[0]:
            try: os.read(fd, 65536)
            except OSError: return
def send(b, t=0.8): os.write(fd, b); drain(t)
def box_open(): return subprocess.run(["pgrep", "-f", "tmux-command-box.sh"], capture_output=True).returncode == 0
drain(1.0)
first = T("list-panes", "-t", "box", "-F", "#{pane_id}").split("\n")[0]
T("select-pane", "-t", first)
send(b"\x01:", 1.0)
print("opens=" + str(box_open()))
send(b"rename-window viaBox ; kill-pane\r", 1.0)
left = T("list-panes", "-t", "box", "-F", "#{pane_id}").split("\n")
print("ran=" + str(T("display", "-p", "-t", "box", "#{window_name}") == "viaBox" and first not in left and len(left) == 1))
send(b"\x01:", 1.0); send(b"kill-server", 0.3); send(b"\x1b", 1.0)
print("esc=" + str(bool(T("list-sessions")) and not box_open()))
send(b"\x01\x10", 0.6); send(b"rename-window viaPrompt\r", 0.8)
print("fallback=" + str(T("display", "-p", "-t", "box", "#{window_name}") == "viaPrompt"))
T("kill-server")
PY
)"
  check() { # check <key> <pass message> <fail message>
    if echo "$result" | grep -qx "$1=True"; then pass "$2"; else fail "$3 — got: $(echo "$result" | tr '\n' ' ')"; fi
  }
  check opens    "Ctrl+a : opens the command box"                       "Ctrl+a : did not open the box"
  check ran      "a command typed in the box runs on the original pane" "command typed in the box did not run correctly"
  check esc      "Esc closes the box without running what was typed"    "Esc did not cancel"
  check fallback "Ctrl+a Ctrl+p still opens the built-in prompt"        "built-in prompt fallback missing"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
echo ""

[ "$FAIL" -eq 0 ]
