#!/usr/bin/env bash
# Tests for ff: the art scaler, the size rules and the setup script
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FFDIR="$REPO_ROOT/config/fastfetch"
SETUP="$REPO_ROOT/setup/fastfetch-config.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { # <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi
}

echo "── art scaler"
if command -v python3 >/dev/null 2>&1; then
  size() { # <cols> <rows>: prints widest x rows of the result
    python3 "$FFDIR/scale-art.py" "$FFDIR/thoughtful.txt" "$1" "$2" \
      | python3 -c 'import sys; L=sys.stdin.buffer.read().decode().splitlines(); print(max(map(len,L)), len(L))'
  }
  fits() { local w h; read -r w h <<<"$(size "$1" "$2")"; [ "$w" -le "$1" ] && [ "$h" -le "$2" ] && echo yes || echo "no: $w x $h"; }
  eq "fits a half pane" "$(fits 45 49)" yes
  eq "fits a short pane" "$(fits 140 12)" yes
  eq "is never enlarged" "$(size 500 500)" "61 32"
else
  echo "  - skipped: no python3"
fi

echo "── size rules"
if command -v tmux >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
  mkdir -p "$TMP/bin"
  # stands in for fastfetch: says which logo it was given
  cat > "$TMP/bin/fastfetch" <<'STUB'
#!/bin/sh
case " $* " in *" --logo none "*) echo LOGO=none ;; *) echo LOGO=art ;; esac
STUB
  chmod +x "$TMP/bin/fastfetch"
  at() { # <cols> <rows>
    local s="ff-test-$$" out=""
    env PATH="$TMP/bin:$PATH" tmux -L "$s" -f /dev/null new-session -d -x "$1" -y "$2" \
      "env PATH='$TMP/bin:$PATH' sh '$FFDIR/ff.sh'; sleep 30"
    for _ in $(seq 40); do
      out="$(tmux -L "$s" capture-pane -p | grep -o 'LOGO=[a-z]*')"
      [ -z "$out" ] || break; sleep 0.25
    done
    tmux -L "$s" kill-server
    echo "${out#LOGO=}"
  }
  eq "70 columns shows the art" "$(at 70 52)" art
  eq "69 columns drops it" "$(at 69 52)" none
  eq "15 rows shows the art" "$(at 100 15)" art
  eq "14 rows drops it" "$(at 100 14)" none
else
  echo "  - skipped: needs tmux and python3"
fi

echo "── setup"
mkdir -p "$TMP/stubs"; printf '#!/bin/sh\n' > "$TMP/stubs/fastfetch"; chmod +x "$TMP/stubs/fastfetch"
run() { env HOME="$TMP/home" PATH="$TMP/stubs:$PATH" bash "$SETUP" "$@" 2>&1; }
mkdir -p "$TMP/home"
run --status >/dev/null
eq "--status changes nothing" "$([ -e "$TMP/home/.zshrc_local" ] && echo written || echo none)" none
printf 'export KEEP=1' > "$TMP/home/.zshrc_local"   # no newline at the end
run >/dev/null; run >/dev/null
eq "adds one alias, even when run twice" "$(grep -c '^alias ff=' "$TMP/home/.zshrc_local")" 1
eq "keeps what was there" "$(grep -c '^export KEEP=1$' "$TMP/home/.zshrc_local")" 1
if command -v zsh >/dev/null 2>&1; then
  eq "the alias points at ff.sh" \
    "$(zsh -fc 'source "$1"; eval "print -r -- ${aliases[ff]}"' _ "$TMP/home/.zshrc_local")" "$FFDIR/ff.sh"
fi
printf 'ff() { echo mine; }\n' > "$TMP/home/.zshrc_local"
run >/dev/null
eq "leaves your own ff alone" "$(cat "$TMP/home/.zshrc_local")" "ff() { echo mine; }"

eq "adds no fastfetch function beside your own ff" "$(grep -c '^fastfetch()' "$TMP/home/.zshrc_local")" 0
: > "$TMP/home/.zshrc_local"; run >/dev/null; run >/dev/null
eq "adds one fastfetch function, even when run twice" "$(grep -c '^fastfetch()' "$TMP/home/.zshrc_local")" 1
printf 'alias fastfetch=mine\n' > "$TMP/home/.zshrc_local"; run >/dev/null
eq "leaves your own fastfetch alone" "$(grep -c '^fastfetch()' "$TMP/home/.zshrc_local")" 0
if command -v zsh >/dev/null 2>&1; then
  : > "$TMP/home/.zshrc_local"; run >/dev/null
  printf '#!/bin/sh\necho "real $*"\n' > "$TMP/stubs/fastfetch"
  eq "fastfetch with arguments is the real one" \
    "$(env PATH="$TMP/stubs:$PATH" zsh -fc 'source "$1"; fastfetch --version' _ "$TMP/home/.zshrc_local")" "real --version"
fi

echo "── art check and profiles"
if command -v python3 >/dev/null 2>&1; then
  p() { env XDG_CONFIG_HOME="$TMP/cfg" python3 "$FFDIR/ffp.py" "$@"; }
  code() { p "$@" >/dev/null 2>&1; echo $?; }
  printf ' /\\_/\\\n( $.$ )\n' > "$TMP/cat.txt"
  printf 'a\tb\n' > "$TMP/tab.txt"
  printf '\033[31mred\n' > "$TMP/ansi.txt"
  printf '\344\270\255\n' > "$TMP/wide.txt"
  printf '\377\n' > "$TMP/bytes.txt"
  printf '   \n' > "$TMP/blank.txt"
  eq "accepts the built-in art" "$(code check "$FFDIR/thoughtful.txt")" 0
  eq "accepts ASCII art" "$(code check "$TMP/cat.txt")" 0
  for bad in tab ansi wide bytes blank missing; do
    eq "rejects $bad" "$(code check "$TMP/$bad.txt")" 1
  done
  eq "escapes \$ for fastfetch" "$(p render "$TMP/cat.txt" 30 5 | sed -n 2p)" '( $$.$$ )'
  eq "hides ASCII art that is too big" "$(code render "$TMP/cat.txt" 3 5)" 1
  eq "refuses bad art" "$(code new bad --art "$TMP/tab.txt")" 1
  eq "refuses a path as a name" "$(code new ../x)" 1
  eq "creates a profile" "$(code new cat --art "$TMP/cat.txt" --accent '#00ff00')" 0
  conf="$TMP/cfg/ff/profiles/cat/config.jsonc"
  eq "recolours hex and escape codes" "$(grep -ciE 'ff2a45|38;2;255;42;69' "$conf")" 0
  eq "will not overwrite" "$(code new cat)" 1
  p use cat >/dev/null
  eq "marks the active profile" "$(p list | grep '^\*')" "* cat"
  eq "paths follow the active profile" "$(p paths | sed -n 1p)" "$TMP/cfg/ff/profiles/cat/art.txt"
  eq "will not delete the active one" "$(code rm cat -y)" 1
  p use streetpunk >/dev/null
  echo n | p rm cat >/dev/null 2>&1
  eq "keeps it without a yes" "$([ -d "$TMP/cfg/ff/profiles/cat" ] && echo kept)" kept
  eq "deletes with -y" "$(code rm cat -y)" 0
  eq "protects the built-in" "$(code rm streetpunk -y)" 1
else
  echo "  - skipped: no python3"
fi

echo "── help"
if command -v python3 >/dev/null 2>&1; then
  h() { sh "$FFDIR/ff.sh" "$@" 2>&1; }
  eq "-h, --help and help say the same" "$(h -h)" "$(h --help)"
  eq "help is that text too" "$(h help)" "$(h --help)"
  missing=""
  for c in check new list use show edit rm; do
    grep -q "^  ff $c " <<<"$(h --help)" || missing="$missing $c:overview"
    for out in "$(h "$c" --help)" "$(h help "$c")"; do
      grep -q '^examples:' <<<"$out" || missing="$missing $c"
    done
  done
  eq "every command is listed and has its own help" "$missing" ""
  eq "internal commands stay out of the help" "$(h --help | grep -cE 'ff (paths|render)')" 0
  eq "--live has help, and starts nothing" "$(h --live --help | head -1)" "usage: ff --live [fastfetch options]"
  eq "an unknown topic fails" "$(h help nope >/dev/null; echo $?)" 1
else
  echo "  - skipped: no python3"
fi

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
