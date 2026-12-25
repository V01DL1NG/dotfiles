#!/usr/bin/env bash
# test-themes.sh — colour sets, styles and the scripts that install them
# (scripts/lib/themes.sh). Temp folders and temp HOMEs only. Must run on bash 3.2.
# shellcheck disable=SC2016  # literal $ in expected text
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }
check()   { local name="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$name"; else fail "$name"; fi; }
refute()  { local name="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$name"; else pass "$name"; fi; }
note()    { echo "  ! $1"; }

# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
trap 'rm -rf "$TMP"' EXIT
# the installer reloads a running tmux: nothing here may find the real server
unset TMUX; export TMUX_TMPDIR="$TMP/no-tmux"; mkdir -p "$TMUX_TMPDIR"

if [ ! -f "$REPO_ROOT/scripts/lib/themes.sh" ]; then
  echo "  ✗ scripts/lib/themes.sh not found"; exit 1
fi
# shellcheck source=scripts/lib/themes.sh
. "$REPO_ROOT/scripts/lib/themes.sh"

SETS="velvet catppuccin streetpunk green"

# ════════════════════════════════════════════════
section "four colour sets"
eq "listed in menu order" "$(theme_colour_list "$REPO_ROOT" | tr '\n' ' ')" "$SETS "
for c in $SETS; do
  check "$c has every colour" theme_colour_vars "$REPO_ROOT" "$c"
  theme_colour_vars "$REPO_ROOT" "$c" > "$TMP/$c.vars" 2>/dev/null
done

# ════════════════════════════════════════════════
section "contrast"
cat > "$TMP/contrast.py" <<'PY'
import sys
def lum(h):
    c = [int(h[i:i+2], 16) / 255 for i in (1, 3, 5)]
    c = [x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
def ratio(a, b):
    x, y = sorted((lum(a), lum(b)), reverse=True)
    return (x + 0.05) / (y + 0.05)
v = dict(l.strip().split("=", 1) for l in open(sys.argv[1]))
pairs = []
def add(back, fgs): pairs.extend((f, back) for f in fgs.split())
add("bg", "text soft muted accent accent2 accent_soft accent2_soft string number good warning error url")
add("panel", "text soft muted accent2 warning")
add("slab", "text accent2")
add("select", "text accent2")
add("bg", " ".join("color%d" % i for i in range(1, 16) if i != 8))
pairs.extend(("on_accent", b) for b in "accent accent2 string number good muted error".split())
n = 0
for f, b in pairs:
    n += 1
    if ratio(v[f], v[b]) < 4.5:
        print("%s %s on %s %s is %.2f" % (f, v[f], b, v[b], ratio(v[f], v[b])))
if n < 40: print("too little was checked")
PY
for c in $SETS; do
  out="$(python3 -B "$TMP/contrast.py" "$TMP/$c.vars" 2>&1)"
  if [ -z "$out" ]; then pass "$c is readable"; else while IFS= read -r l; do fail "$c: $l"; done <<<"$out"; fi
done

# ════════════════════════════════════════════════
section "render"
printf 'a=#ff2a45\n' > "$TMP/r.vars"
printf '%s\n' 'x @a@ @a:hex@ {@a:iterm@} #{@popup_style} u@{{ .HostName }}' > "$TMP/r.tpl"
check "renders" theme_render "$TMP/r.vars" "$TMP/r.tpl" "$TMP/r.out"
eq "all three forms; other @ text stays" "$(cat "$TMP/r.out")" \
  'x #ff2a45 ff2a45 {"Red Component": 1.000000, "Green Component": 0.164706, "Blue Component": 0.270588} #{@popup_style} u@{{ .HostName }}'
printf '%s\n' 'v=a & \b' > "$TMP/r2.vars"; echo '<@v@>' > "$TMP/r2.tpl"
theme_render "$TMP/r2.vars" "$TMP/r2.tpl" "$TMP/r2.out"
eq "a value is inserted literally" "$(cat "$TMP/r2.out")" '<a & \b>'
echo 'old content' > "$TMP/r3.out"; echo '@nope@' > "$TMP/r3.tpl"
msg="$(theme_render "$TMP/r.vars" "$TMP/r3.tpl" "$TMP/r3.out" 2>&1)"; status=$?
eq "an unknown placeholder returns 1" "$status" "1"
case "$msg" in *nope*) pass "and is named" ;; *) fail "and is named (got: $msg)" ;; esac
eq "destination unchanged" "$(cat "$TMP/r3.out")" "old content"

# ════════════════════════════════════════════════
section "bad colour files"
FIX="$TMP/fix with space"; mkdir -p "$FIX/themes/colours"
src="$REPO_ROOT/themes/colours/streetpunk.conf"
awk '{printf "%s\r\n", $0}' "$src" > "$FIX/themes/colours/crlf.conf"
check "CRLF works" theme_colour_vars "$FIX" crlf
eq "with no CR left" "$(theme_colour_vars "$FIX" crlf 2>/dev/null | tr -cd '\r' | wc -c | tr -d ' ')" "0"
bad_set() {  # bad_set <label> <name> — the file exists; expect a refusal naming accent
  local out err status
  out="$(theme_colour_vars "$FIX" "$2" 2>"$TMP/err")"; status=$?; err="$(cat "$TMP/err")"
  eq "$1: returns 1" "$status" "1"
  eq "$1: prints no values" "$out" ""
  case "$err" in *"'$2'"*"'accent'"*) pass "$1: names the set and the key" ;; *) fail "$1: names the set and the key (got: $err)" ;; esac
}
grep -v '^accent=' "$src" > "$FIX/themes/colours/missing.conf"; bad_set "missing key" missing
sed 's/^accent=.*/accent=red/' "$src" > "$FIX/themes/colours/word.conf"; bad_set "a word" word
sed 's/^accent=.*/accent=#fff/' "$src" > "$FIX/themes/colours/short.conf"; bad_set "short form" short
{ printf 'title=$(touch "%s/pwned") `touch "%s/pwned"`\n' "$TMP" "$TMP"; grep -v '^title=' "$src"; } \
  > "$FIX/themes/colours/evil.conf"
theme_colour_vars "$FIX" evil >/dev/null 2>&1; theme_get "$FIX/themes/colours/evil.conf" title >/dev/null
refute "nothing in a colour file is executed" test -e "$TMP/pwned"
for bad in "../velvet" "" "Velvet" "-x" "velvet/" "a b" nope; do
  refute "rejects the name '$bad'" theme_colour_exists "$REPO_ROOT" "$bad"
done

# ════════════════════════════════════════════════
STYLES="simple slabs matrix"
section "all 12 combinations"
PLACEHOLDER='@[a-z][a-z0-9_]*(:hex|:iterm)?@'
eq "styles in menu order" "$(theme_style_list "$REPO_ROOT" | tr '\n' ' ')" "$STYLES "
# build <colour> <style> <folder> — the file list goes to <folder>/list
build() { mkdir -p "$3"; theme_files "$REPO_ROOT" "$1" "$2" "$3" > "$3/list"; }
for c in $SETS; do for s in $STYLES; do
  d="$TMP/gen/$c-$s"; bad=""
  build "$c" "$s" "$d" 2>"$TMP/err" || bad="build: $(cat "$TMP/err")"
  build "$c" "$s" "$d.again" 2>/dev/null
  while IFS='|' read -r kind src rel _; do
    [ -s "$src" ] || { bad="$bad empty:$kind"; continue; }
    cmp -s "$src" "$d.again/${src##*/}" || bad="$bad not-deterministic:$kind"
    grep -qE -- "$PLACEHOLDER" "$src" && bad="$bad placeholder:$kind"
    case "$rel" in *.json) python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$src" 2>/dev/null || bad="$bad json:$kind" ;; esac
    if [ "$kind" != iterm ]; then
      for hex in $( { grep -oE '#[0-9a-fA-F]{6}' "$src"; [ "$kind" = ghostty ] && sed -nE 's/^[^#].*[= ]([0-9a-fA-F]{6})$/#\1/p' "$src"; } | tr 'A-F' 'a-f' | sort -u); do
        grep -qix -- "[a-z0-9_]*=$hex" "$TMP/$c.vars" || bad="$bad foreign:$kind:$hex"
      done
    fi
  done < "$d/list"
  zsh -n "$d/zshrc" 2>/dev/null || bad="$bad zsh-syntax"
  [ "$(grep -cE '^# >>> (homebrew|clipboard|yazi)$' "$d/zshrc")" = 3 ] || bad="$bad marker-blocks"
  grep -qE '#@slot|(>>>|<<<) slot' "$d/zshrc" && bad="$bad slot-residue"
  eq "$c $s builds cleanly" "$bad" ""
done; done
eq "slabs destinations" "$(cut -d'|' -f1,3 "$TMP/gen/velvet-slabs/list" | tr '\n' ';')" \
  "zshrc|.zshrc;theme|oh-my-posh/dotfiles.omp.json;tmux|.tmux.theme.conf;nvim|.config/dotfiles/theme.lua;iterm|Library/Application Support/iTerm2/DynamicProfiles/dotfiles.json;kitty|.config/kitty/kitty.conf;ghostty|.config/ghostty/config;"
check "oh-my-posh styles load the fixed theme file" grep -qF 'OMP_THEME="$HOME/oh-my-posh/dotfiles.omp.json"' "$TMP/gen/green-matrix/zshrc"
check "the history header follows the style" grep -qF -- "--header='╡ SCAN ╞'" "$TMP/gen/green-matrix/zshrc"
check "the iTerm2 profiles keep fixed names and GUIDs" python3 -c '
import json,sys
p=json.load(open(sys.argv[1]))["Profiles"]
assert [x["Name"] for x in p]==["Dotfiles","Dotfiles Glass"]
assert [x["Guid"] for x in p]==["dotfiles-theme-001","dotfiles-theme-002"]
assert p[1]["Dynamic Profile Parent Name"]=="Dotfiles"
assert all(x["Option Key Sends"]==2 and x["Right Option Key Sends"]==0 for x in p)
bg=p[0]["Background Color"]; assert tuple(round(bg[k+" Component"]*255) for k in ("Red","Green","Blue"))==(2,8,3)
' "$TMP/gen/green-matrix/iterm.json"

section "the simple and matrix rules"
d="$TMP/gen/velvet-simple"
eq "simple lists no Oh My Posh theme" "$(grep -c '^theme|' "$d/list")" "0"
refute "simple does not start Oh My Posh" grep -q 'oh-my-posh init' "$d/zshrc"
check "simple needs no Nerd Font" python3 -c '
import sys
for f in sys.argv[1:]:
    t=open(f,encoding="utf-8").read()
    assert not any(0xE000<=ord(ch)<=0xF8FF for ch in t), f
    assert "\\ue" not in t.lower(), f
' "$d/zshrc" "$d/tmux.conf"
refute "matrix labels no made-up readings" grep -qwE 'CPU|MEM|RAM|NET' "$TMP/gen/green-matrix/tmux.conf" "$TMP/gen/green-matrix/prompt.omp.json"

section "tmux"
if command -v tmux >/dev/null 2>&1; then
  sed '/^# Plugins (TPM)/,$d' "$REPO_ROOT/config/tmux.conf" > "$TMP/base.conf"
  mkdir -p "$TMP/th" "$TMP/sock"
  tm() { env -u TMUX HOME="$TMP/th" TMUX_TMPDIR="$TMP/sock" LC_ALL=en_US.UTF-8 tmux -L "themes-$$" "$@"; }
  everything() { tm show -g; tm show -gw; }
  names() { grep -oE '^(set|setw) +-g +[^ ]+' "$1" | awk '{print $3}' | sort | tr '\n' ' '; }
  want="$(names "$TMP/gen/velvet-slabs/tmux.conf")"
  for s in $STYLES; do
    t="$TMP/gen/green-$s/tmux.conf"
    tm kill-server >/dev/null 2>&1; tm -f /dev/null new-session -d "sleep 60"
    tm source-file "$TMP/base.conf" >/dev/null 2>&1; everything > "$TMP/fresh"
    eq "$s: tmux accepts the theme" "$(tm source-file "$t" 2>&1; echo $?)" "0"
    tm source-file "$TMP/base.conf" >/dev/null 2>&1
    eq "$s: switching back leaves nothing behind" "$(everything | diff "$TMP/fresh" - | head -4)" ""
    eq "$s: sets the same options as slabs" "$(names "$t")" "$want"
  done
  unknown=""
  for o in $want; do grep -qE "^(set|setw) +-g +$o( |\$)" "$REPO_ROOT/config/tmux.conf" || unknown="$unknown $o"; done
  eq "every themed option has a default in tmux.conf" "$unknown" ""
  tm kill-server >/dev/null 2>&1
else note "tmux not installed: tmux themes not loaded"; fi

section "prompt renders"
if command -v oh-my-posh >/dev/null 2>&1; then
  for s in slabs matrix; do
    out="$(env HOME="$TMP" XDG_CACHE_HOME="$TMP/cache" oh-my-posh print primary --config "$TMP/gen/green-$s/prompt.omp.json" \
      --shell zsh --escape=false --pwd "$TMP" --status 127 2>&1)"; status=$?
    eq "$s renders" "$status" "0"
    case "$out" in *"unable to"*|*"invalid"*) fail "$s: no template error ($out)" ;; *) pass "$s: no template error" ;; esac
    if [ "$s" = matrix ]; then
      case "$out" in *0x7F*) pass "matrix shows the real exit code in hex" ;; *) fail "matrix shows the real exit code in hex (got: $out)" ;; esac
    fi
  done
else note "oh-my-posh not installed: prompts not rendered"; fi

section "unknown names and broken templates"
for pair in "nope slabs" "velvet nope"; do
  out="$(theme_files "$REPO_ROOT" ${pair% *} ${pair#* } "$TMP/gen" 2>"$TMP/err")"; status=$?
  eq "$pair: returns 1" "$status" "1"; eq "$pair: no list" "$out" ""
  check "$pair: names it" grep -q nope "$TMP/err"
done
BR="$TMP/broken repo"; mkdir -p "$BR"; cp -R "$REPO_ROOT/themes" "$REPO_ROOT/shell" "$BR/"
echo '@nope@' >> "$BR/themes/styles/slabs/tmux.conf"; mkdir -p "$TMP/brgen"
out="$(theme_files "$BR" velvet slabs "$TMP/brgen" 2>/dev/null)"; status=$?
eq "a template with an unknown placeholder: returns 1" "$status" "1"
eq "and lists nothing" "$out" ""

section "containers"
mkdir -p "$TMP/bin" "$TMP/direct" "$TMP/imported" "$TMP/old"
for stub in brew oh-my-posh curl; do printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/$stub"; chmod +x "$TMP/bin/$stub"; done
in_home() { local h="$1"; shift; env HOME="$h" XDG_CONFIG_HOME="$h/.config" DOTFILES_ITERM_APP="$TMP/none.app" PATH="$TMP/bin:$PATH" "$@"; }
check "packs green matrix" bash "$REPO_ROOT/scripts/profile.sh" pack green matrix -o "$TMP/gm.profile.sh"
in_home "$TMP/direct" bash "$REPO_ROOT/choose-profile.sh" green matrix >/dev/null 2>&1
check "imports it" in_home "$TMP/imported" bash "$REPO_ROOT/scripts/profile.sh" import "$TMP/gm.profile.sh"
for rel in .zshrc oh-my-posh/dotfiles.omp.json .tmux.theme.conf .config/dotfiles/theme.lua; do
  check "import matches a direct install: $rel" cmp -s "$TMP/direct/$rel" "$TMP/imported/$rel"
done
# container <file> <destination> — a one-file container
container() { printf "#!/usr/bin/env bash\n# Tools: \n_FILES=(\n  '\$HOME/%s|%s'\n)\n" "$2" "$(printf 'x' | base64)" > "$1"; }
container "$TMP/p10k.profile.sh" .p10k.zsh
check "an old Powerlevel10k container still imports" in_home "$TMP/old" bash "$REPO_ROOT/scripts/profile.sh" import "$TMP/p10k.profile.sh"
container "$TMP/other.profile.sh" .config/dotfiles/other.lua
refute "another file next to theme.lua is refused" in_home "$TMP/old" bash "$REPO_ROOT/scripts/profile.sh" import "$TMP/other.profile.sh"

section "doctor"
out="$(in_home "$TMP/direct" bash "$REPO_ROOT/doctor.sh" 2>&1 || true)"
case "$out" in *"theme file found: $TMP/direct/oh-my-posh/dotfiles.omp.json"*) pass "finds the prompt theme" ;; *) fail "finds the prompt theme" ;; esac

section "a comma-decimal locale"
if grep -qiE '^cs_CZ\.utf-?8$' <<<"$(locale -a 2>/dev/null)"; then
  mkdir -p "$TMP/cs"
  (export LC_ALL=cs_CZ.UTF-8; theme_files "$REPO_ROOT" green matrix "$TMP/cs" >/dev/null)
  check "iTerm2 profile is the same bytes as in any locale" cmp -s "$TMP/cs/iterm.json" "$TMP/gen/green-matrix/iterm.json"
else note "no cs_CZ locale: skipped"; fi

echo ""
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
