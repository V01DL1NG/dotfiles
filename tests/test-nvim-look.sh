#!/usr/bin/env bash
# test-nvim-look.sh — the look of Neovim, using this checkout's init.lua in
# folders of its own. The installed Neovim is never touched: plugins are only
# copied from it. Parts run in a private tmux server. Must run on bash 3.2.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }
check()   { local label="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$label"; else fail "$label"; fi; }
eq()      { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (expected '$3', got '$2')"; fi; }
has()     { if grep -qE -- "$3" <<<"$2"; then pass "$1"; else fail "$1 (no match for '$3' in: $(head -c 300 <<<"$2"))"; fi; }
hasnt()   { if grep -qE -- "$3" <<<"$2"; then fail "$1 (matched '$3')"; else pass "$1"; fi; }
skip()    { echo "  ! test-nvim-look.sh skipped: $1"; echo "SKIPPED"; exit 0; }

command -v nvim >/dev/null 2>&1 || skip "nvim not installed"
command -v tmux >/dev/null 2>&1 || skip "tmux not installed"

# short path: Neovim's server socket has a length limit
# checked step by step: if mktemp failed, TMP must never become the current
# folder, because the cleanup below deletes it
TMP="$(mktemp -d /tmp/nvl.XXXXXX)" || exit 1
TMP="$(cd "${TMP:?}" && pwd -P)" || exit 1
SOCK="nvlook-$$"
T() { tmux -L "$SOCK" -f /dev/null "$@"; }
trap 'T kill-server >/dev/null 2>&1; chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT

SB="$TMP/sb"
mkdir -p "$SB/home" "$SB/config/nvim" "$SB/data/nvim" "$SB/state" "$SB/cache" "$TMP/work"
ln -s "$REPO_ROOT/config/init.lua" "$SB/config/nvim/init.lua"
for d in lazy mason; do
  [ -d "$HOME/.local/share/nvim/$d" ] && cp -R "$HOME/.local/share/nvim/$d" "$SB/data/nvim/$d"
done
NVENV=(env "HOME=$SB/home" "XDG_CONFIG_HOME=$SB/config" "XDG_DATA_HOME=$SB/data"
       "XDG_STATE_HOME=$SB/state" "XDG_CACHE_HOME=$SB/cache" "GIT_CONFIG_NOSYSTEM=1")
nv() { "${NVENV[@]}" nvim "$@"; }

# install whatever the copy lacks (needs the network)
nv --headless "+Lazy! install" +qa >"$TMP/install.log" 2>&1 </dev/null
[ -d "$SB/data/nvim/lazy/tokyonight.nvim" ] && [ -d "$SB/data/nvim/lazy/nvim-tree.lua" ] ||
  skip "plugins could not be installed"

# lua_eval <expression> — its value in a headless Neovim with the config loaded
lua_eval() {
  (cd "$TMP/work" && nv --headless -c "lua io.stdout:write(tostring($1))" -c 'qa!' 2>/dev/null </dev/null)
}
# lua_file <script> — run it in a headless Neovim; prints what it writes
lua_file() { (cd "$TMP/work" && nv --headless -c "luafile $1" -c 'qa!' 2>/dev/null </dev/null); }

# ── Neovim in a real terminal ────────────────────────────────────────────────
NSOCK="$TMP/n.sock"
# wait_for <command…> — until it succeeds, for up to 30 seconds (a busy machine
# can be slow to start Neovim)
wait_for() { local end=$((SECONDS + 30)); while ! "$@" >/dev/null 2>&1; do [ "$SECONDS" -lt "$end" ] || return 1; sleep 0.1; done; }
alive()  { [ ! -f "$TMP/exit" ]; }
exited() { [ -f "$TMP/exit" ]; }
status() { cat "$TMP/exit" 2>/dev/null; }
# remote <lua expression> — evaluate it in the running Neovim
remote() {
  local expr="${1//\'/\'\'}"
  perl -e 'alarm 15; exec @ARGV' -- "${NVENV[@]}" nvim --headless --server "$NSOCK" \
    --remote-expr "luaeval('$expr')" 2>/dev/null </dev/null
}
ready() { [ "$(remote 'vim.v.vim_did_enter')" = 1 ]; }
# start_in <folder> <columns> [nvim arguments, as one shell string]
start_in() {
  local dir="$1" cols="$2" args="${3:-}"
  T kill-server >/dev/null 2>&1
  rm -f "$TMP/exit" "$NSOCK"
  local command="$(printf '%q ' "${NVENV[@]}") nvim --listen '$NSOCK' $args"
  [ -z "${PIPE_IN:-}" ] || command="$PIPE_IN | $command"
  T new-session -d -s n -x "$cols" -y 30 -c "$dir" \
    "$command; echo \$? > '$TMP/exit'; sleep 600"
  wait_for ready || { echo "  (Neovim did not start: $args)"; return 1; }
}
start_nvim() { start_in "$TMP/work" "$@"; }
keys()   { T send-keys -t n "$@"; }
# type <text> — send it literally, then Enter
cmdline() { T send-keys -t n -l -- "$1"; T send-keys -t n Enter; }
screen() { T capture-pane -p -t n; }
screen_has() { screen | grep -qE -- "$1"; }
settle() { sleep 0.4; }
# a long error waits for a key before Neovim answers again
dismiss() { if screen_has 'Press ENTER'; then keys Enter; settle; fi; }

# ════════════════════════════════════════════════
section "starts clean"
out="$(cd "$TMP/work" && nv --headless '+lua io.stdout:write(vim.fn.execute("messages"))' +qa 2>&1 </dev/null)"
hasnt "no errors on start" "$out" '(Error|E[0-9]+:|stack traceback)'

section "colours"
has "uses TokyoNight, recoloured" "$(lua_eval 'vim.g.colors_name')" '^tokyonight'
hex() { lua_eval "(function() local h = vim.api.nvim_get_hl(0, {name = '$1', link = false}) return h.$2 and string.format('#%06x', h.$2) or 'none' end)()"; }
eq "background" "$(hex Normal bg)" "#0d0508"
eq "text" "$(hex Normal fg)" "#f4e9ec"
has "current line number stands out" "$(hex CursorLineNr fg)" '^#(2ff3ff|ff2a45)$'

# every group a person reads text in: defined, at least 4.5:1, never the
# decoration red
cat > "$TMP/contrast.lua" <<'LUA'
local groups = vim.split(vim.env.WANTED_GROUPS, "%s+", { trimempty = true })
local function get(name) return vim.api.nvim_get_hl(0, { name = name, link = false }) end
local function lum(c)
  local function part(v)
    v = v / 255
    return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * part(math.floor(c / 65536)) + 0.7152 * part(math.floor(c / 256) % 256)
    + 0.0722 * part(c % 256)
end
local normal = get("Normal")
for _, name in ipairs(groups) do
  local h = get(name)
  if next(h) == nil then
    io.stdout:write(name .. " is not defined\n")
  else
    local fg, bg = h.fg or normal.fg, h.bg or normal.bg
    if h.reverse then fg, bg = bg, fg end
    local a, b = lum(fg), lum(bg)
    if a < b then a, b = b, a end
    local ratio = (a + 0.05) / (b + 0.05)
    if ratio < 4.5 then
      io.stdout:write(string.format("%s %.2f (#%06x on #%06x)\n", name, ratio, fg, bg))
    end
    if fg == 0x7a4a54 then io.stdout:write(name .. " uses the decoration red for text\n") end
  end
end
LUA
READABLE="Normal Comment LineNr CursorLineNr Visual Search IncSearch CurSearch
  Pmenu PmenuSel NormalFloat NvimTreeNormal NvimTreeFolderName NvimTreeGitDirty
  NvimTreeGitNew TelescopeNormal TelescopeSelection CmpItemAbbr CmpItemAbbrMatch
  CmpItemKind IlluminatedWordText WhichKey WhichKeyDesc WhichKeyGroup
  DiagnosticError DiagnosticWarn DiagnosticInfo DiagnosticHint GitSignsAdd
  GitSignsChange GitSignsDelete lualine_a_normal lualine_a_insert lualine_a_visual
  lualine_a_command lualine_b_normal lualine_c_normal BufferLineBufferSelected
  BufferLineBufferVisible BufferLineBackground BufferLineModified
  BufferLineModifiedSelected BufferLineModifiedVisible WinBar WinBarNC"
contrast() {
  local out
  out="$(export WANTED_GROUPS="$1"; lua_file "$TMP/contrast.lua")"
  if [ -z "$out" ]; then pass "$2"
  else while IFS= read -r line; do fail "contrast: $line"; done <<<"$out"; fi
}
contrast "$(echo $READABLE)" "every text group is readable"

distinct() {
  local g values=""
  for g in "$@"; do values="$values$(hex "$g" fg)
"; done
  [ "$(printf '%s' "$values" | grep -v none | sort -u | wc -l | tr -d ' ')" = "$#" ]
}
check "the four diagnostic colours differ" distinct DiagnosticError DiagnosticWarn DiagnosticInfo DiagnosticHint
check "added, changed and removed differ" distinct GitSignsAdd GitSignsChange GitSignsDelete

section "theme file"
mkdir -p "$SB/home/.config/dotfiles"
THEME_FILE="$SB/home/.config/dotfiles/theme.lua"
# use_theme <colour> <style> — the theme file as the installer writes it
use_theme() {
  rm -rf "$TMP/themegen"; mkdir -p "$TMP/themegen"
  (. "$REPO_ROOT/scripts/lib/themes.sh" && theme_files "$REPO_ROOT" "$1" "$2" "$TMP/themegen" >/dev/null) &&
    cp "$TMP/themegen/theme.lua" "$THEME_FILE"
}
cat > "$TMP/startup.lua" <<'LUA'
local n = _G.theme_warnings or {}
io.stdout:write(string.format("%d|%s", #n, tostring(vim.api.nvim_get_hl(0, { name = "Normal" }).bg and string.format("#%06x", vim.api.nvim_get_hl(0, { name = "Normal" }).bg))))
LUA
use_theme green slabs
eq "green: background" "$(hex Normal bg)" "#020803"
eq "green: errors are not the accent" "$(hex DiagnosticError fg)" "#ff5f6d"
for broken in 'return {' 'return 5' 'return { colors = { bg = "red" } }'; do
  printf '%s\n' "$broken" > "$THEME_FILE"
  eq "broken '$broken': one warning, no error, built-in colours" "$(lua_file "$TMP/startup.lua")" "1|#0d0508"
done
use_theme velvet simple
eq "simple: no icons in the status bar" "$(lua_eval 'require("lualine").get_config().options.icons_enabled')" "false"
eq "velvet: background" "$(hex Normal bg)" "#0e050f"
printf 'local a = 1\n' > "$TMP/work/themed.lua"
use_theme green matrix
if start_nvim 140 'themed.lua'; then
  settle; settle
  hasnt "matrix: starts without an error message" "$(screen)" '(E[0-9]+:|stack traceback)'
  has "matrix: framed path line" "$(screen)" '╡.*themed\.lua.*╞'
  cmdline ':qa!'; wait_for exited
else fail "matrix: Neovim did not start"; fi
rm -f "$THEME_FILE" "$TMP/work/themed.lua"
eq "without a theme file: the built-in colours" "$(hex Normal bg)" "#0d0508"

section "less noise"
eq "no column-80 line" "$(lua_eval 'vim.o.colorcolumn')" ""
eq "no column highlight" "$(lua_eval 'vim.o.cursorcolumn')" "false"
eq "current line highlighted" "$(lua_eval 'vim.o.cursorline')" "true"
eq "line numbers" "$(lua_eval 'vim.o.number')" "true"
eq "relative numbers" "$(lua_eval 'vim.o.relativenumber')" "true"
eq "text width unchanged" "$(lua_eval 'vim.o.textwidth')" "80"
hasnt "gruvbox is gone" "$(cat "$REPO_ROOT/config/init.lua")" 'gruvbox'

section "status bar"
mkdir -p "$TMP/repo" && (cd "$TMP/repo" && git init -q && git symbolic-ref HEAD refs/heads/trial)
printf 'local a = 1\nlocal b = 2\n' > "$TMP/repo/one.lua"
start_in "$TMP/repo" 140 'one.lua'
wait_for screen_has 'NORMAL.*Ln 1'
bar="$(screen | grep -E 'Ln [0-9]+' | tail -1)"
has "mode" "$bar" 'NORMAL'
has "branch" "$bar" 'trial'
has "line and column" "$bar" 'Ln 1, Col 1'
has "indent width" "$bar" 'Spaces: 4'
has "encoding" "$bar" '(utf-8|UTF-8)'
has "line ending" "$bar" 'LF'
has "file type" "$bar" 'lua'
hasnt "no word count" "$bar" '🔤'
keys i; wait_for screen_has 'INSERT'
has "mode follows" "$(screen | tail -3)" 'INSERT'
keys Escape; cmdline ':qa!'

# helpers for what is open in the running Neovim
windows() { remote '(function() local n = 0 for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do if vim.api.nvim_win_get_config(w).relative == "" then n = n + 1 end end return n end)()'; }
bufnr_of() { remote "vim.fn.bufnr('$1\$')"; }
messages() { remote 'vim.fn.execute("messages")'; }
current_name() { remote 'vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")'; }
buf_state() { remote "(function() local b = $1 return tostring(vim.api.nvim_buf_is_loaded(b)) .. ' ' .. tostring(vim.bo[b].modified) .. ' ' .. table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), '|') end)()"; }
listed() { remote "tostring(vim.fn.buflisted($1) == 1)"; }
edit_line() { remote "(function() vim.api.nvim_buf_set_lines(0, 0, 1, false, {'$1'}) return 1 end)()" >/dev/null; settle; }
new_files() { printf 'local a = 1\n' > "$TMP/repo/one.lua"; printf 'local b = 2\n' > "$TMP/repo/two.lua"; }
open_sidebar() { cmdline ':NvimTreeOpen'; settle; cmdline ':wincmd p'; settle; }
# right_click <text on the top line> — a real mouse event through the terminal
right_click() {
  local col
  col="$(python3 -c 'import sys; print(sys.argv[1].index(sys.argv[2]) + 1)' "$(screen | head -1)" "$1")" || return 1
  T send-keys -t n -l -- "$(printf '\033[<2;%d;1M\033[<2;%d;1m' "$col" "$col")"
  settle
}

section "file tabs"
new_files
start_in "$TMP/repo" 120 'one.lua two.lua'
wait_for screen_has 'two\.lua'
has "both files have a tab" "$(screen | head -1)" 'one\.lua.*two\.lua'
edit_line 'changed'
has "unsaved changes are marked" "$(screen | head -1)" '●'
cmdline ':e!'; settle

section "closing a tab"
open_sidebar
before="$(windows)"; one="$(bufnr_of one.lua)"
remote "punk_close_buffer($one) or 1" >/dev/null; settle
eq "layout is kept" "$(windows)" "$before"
eq "another file takes its place" "$(current_name)" "two.lua"
eq "the closed file is gone from the tabs" "$(listed "$one")" "false"

edit_line 'precious'; two="$(bufnr_of two.lua)"
remote "punk_close_buffer($two) or 1" >/dev/null; settle
eq "unsaved: still open, changed, text intact" "$(buf_state "$two")" "true true precious"
eq "unsaved: still a tab" "$(listed "$two")" "true"
has "unsaved: the user is told" "$(messages)" 'unsaved changes'
right_click 'two.lua'
eq "unsaved: a real right click keeps it too" "$(buf_state "$two")" "true true precious"
eq "the click leaves Neovim running" "$(remote '1 + 1')" "2"
cmdline ':e!'; settle

right_click 'two.lua'
eq "a right click closes a saved tab" "$(listed "$two")" "false"
eq "closing the last file keeps Neovim" "$(remote '1 + 1')" "2"
eq "with an empty editor" "$(current_name)" ""
eq "and the sidebar" "$(windows)" "$before"
cmdline ':qa!'

opts_types="(function() local o = require('bufferline.config').options return table.concat({type(o.close_command), type(o.right_mouse_command), type(o.middle_mouse_command)}, ' ') end)()"
eq "no mouse action is bufferline's forced delete" "$(lua_eval "$opts_types")" "function function function"

section "path line"
mkdir -p "$TMP/repo/config"; echo '-- x' > "$TMP/repo/config/init.lua"
start_in "$TMP/repo" 120 'config/init.lua'
shown() { remote 'vim.wo.winbar == "" and "" or vim.api.nvim_eval_statusline(vim.wo.winbar, {winid = 0, use_winbar = true}).str'; }
has "folder, then file" "$(shown)" 'config.*›.*init\.lua'
has "on screen" "$(screen | sed -n 2p)" 'config.*›.*init\.lua'
cmdline ':NvimTreeOpen'; settle
eq "none in the sidebar" "$(shown)" ""
cmdline ':wincmd p'; settle
cmdline ':help'; settle
eq "none in help" "$(shown)" ""
cmdline ':close'; cmdline ':new | terminal'; settle
eq "none in a terminal" "$(shown)" ""
cmdline ':bwipeout!'; settle
cmdline ':e .git/COMMIT_EDITMSG'; settle
eq "none in a commit message" "$(shown)" ""
eq "none in a floating window" "$(remote '(function() local w = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, {relative = "editor", row = 1, col = 1, width = 10, height = 3}) local v = vim.wo[w].winbar vim.api.nvim_win_close(w, true) return v end)()')" ""
cmdline ':qa!'

# the path line is read as a template: a file name must never run as one
printf 'x\n' > "$TMP/repo/%{writefile([],'ran')}.txt"
printf 'vim.cmd.edit(vim.fn.fnameescape("%s"))\n' "%{writefile([],'ran')}.txt" > "$TMP/open-odd.lua"
start_in "$TMP/repo" 120 "-c 'luafile $TMP/open-odd.lua'"
settle
has "an odd file name is shown as it is" "$(shown)" '%\{writefile'
check "and nothing in it ran" test ! -e "$TMP/repo/ran"
cmdline ':qa!'

# ════════════════════════════════════════════════
sidebars() { remote '(function() local n = 0 for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "NvimTree" then n = n + 1 end end return n end)()'; }
editors() { remote '(function() local n = 0 for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do if vim.api.nvim_win_get_config(w).relative == "" and vim.bo[vim.api.nvim_win_get_buf(w)].filetype ~= "NvimTree" then n = n + 1 end end return n end)()'; }
in_sidebar() { remote 'tostring(vim.bo.filetype == "NvimTree")'; }
# one <label> — one sidebar, and the cursor in the editor
one_sidebar() { settle; eq "$1: one sidebar" "$(sidebars)" "1"; eq "$1: cursor in the editor" "$(in_sidebar)" "false"; }
no_sidebar() { settle; eq "$1: no sidebar" "$(sidebars)" "0"; }
# ends <label> — Neovim has quit, with status 0
ends() { if wait_for exited; then eq "$1" "$(status)" "0"; else fail "$1 (Neovim is still running)"; fi; }
space() { keys Space; keys "$1"; settle; }
fresh() { new_files; printf 'local c = 3\n' > "$TMP/repo/three.lua"; start_in "$TMP/repo" "${2:-120}" "$1"; settle; }

section "the sidebar opens with a file or folder"
fresh 'one.lua';                     one_sidebar "a file"
cmdline ':qa!'
fresh 'brand-new.txt';               one_sidebar "a new file"
cmdline ':qa!'
fresh 'one.lua two.lua three.lua';   one_sidebar "three files"
cmdline ':qa!'
fresh 'config';                      one_sidebar "a folder"
eq "a folder: beside one empty editor" "$(editors) [$(current_name)]" "1 []"
has "a folder: the sidebar shows it" "$(screen)" 'init\.lua'
cmdline ':q'; ends "a folder: :q quits"

section "the sidebar stays shut"
fresh '';                            no_sidebar "no argument"; cmdline ':qa!'
mkdir -p "$TMP/repo/.git/rebase-merge"; : > "$TMP/repo/.git/COMMIT_EDITMSG"; : > "$TMP/repo/.git/rebase-merge/git-rebase-todo"
fresh '.git/COMMIT_EDITMSG';         no_sidebar "a commit message"; cmdline ':q'; ends "a commit message: :q quits"
fresh '.git/rebase-merge/git-rebase-todo'; no_sidebar "a rebase list"; cmdline ':q'; ends "a rebase list: :q quits"
fresh '-d one.lua two.lua';          no_sidebar "comparing files"; cmdline ':qa'; ends "comparing files: :qa quits"
new_files; PIPE_IN="printf 'piped text\n'" start_in "$TMP/repo" 120 '-'; no_sidebar "piped input"
cmdline ':q!'; ends "piped input: :q! quits"
new_files; PIPE_IN="printf 'piped text\n'" start_in "$TMP/repo" 120 '- '; cmdline ':qa!'
fresh 'one.lua' 90;                  no_sidebar "90 columns"
space n; eq "90 columns: Space n opens it" "$(sidebars)" "1"
cmdline ':qa!'

section "sidebar shortcuts"
fresh 'one.lua'
space n; eq "Space n closes it" "$(sidebars)" "0"
space n; eq "Space n opens it again" "$(sidebars)" "1"
cmdline ':wincmd l'; settle
space e; eq "Space e moves into it" "$(in_sidebar)" "true"
cmdline ':qa!'

section "git commit"
mkdir -p "$TMP/commit" && (cd "$TMP/commit" && git init -q && echo x > f && git add f)
T kill-server >/dev/null 2>&1; rm -f "$TMP/exit" "$NSOCK"
T new-session -d -s n -x 120 -y 30 -c "$TMP/commit" \
  "$(printf '%q ' "${NVENV[@]}") GIT_EDITOR=\"nvim --listen $NSOCK\" git -c user.name=t -c user.email=t@example.invalid commit -q; echo \$? > '$TMP/exit'; sleep 600"
wait_for ready; no_sidebar "git commit"
keys i; keys -l 'made in neovim'; keys Escape; cmdline ':wq'
ends "git commit: :wq finishes the commit"
eq "git commit: it exists" "$(cd "$TMP/commit" && git log --format=%s 2>/dev/null)" "made in neovim"

section "quitting with everything saved"
for how in ':q' ':wq' ':x' ZZ 'Space q' 'Space Q' ':qa'; do
  fresh 'one.lua'
  case "$how" in
    ZZ) keys -l ZZ ;;
    'Space '*) space "${how#Space }" ;;
    *) cmdline "$how" ;;
  esac
  ends "$how quits"
done

section "several files: trying again quits, as before"
# Neovim refuses the first quit while files are still unopened (E173) and allows
# the next one only if no other command ran in between. Plugins run commands of
# their own now and then, so it can take another try or two; on the old config
# too. What must never happen is that no number of tries works.
for how in 'Space q' ZZ ':x'; do
  fresh 'one.lua two.lua three.lua'
  quit_once() { case "$how" in ZZ) keys -l ZZ ;; 'Space q') space q ;; *) cmdline "$how" ;; esac; settle; }
  quit_once
  # read the screen: asking Neovim anything would itself be a command in between
  has "$how: the first try says why" "$(screen)" 'E173'
  tries=1
  while alive && [ "$tries" -lt 5 ]; do
    dismiss; quit_once; tries=$((tries + 1))
  done
  ends "$how: trying again quits"
  alive && cmdline ':qa!'
done

section "quitting with unsaved changes loses nothing"
for how in ':q' 'Space q' ':qa'; do
  fresh 'one.lua'; edit_line 'precious'
  case "$how" in 'Space '*) space q ;; *) cmdline "$how" ;; esac
  settle; dismiss
  eq "$how: still running" "$(remote '1 + 1')" "2"
  has "$how: says why" "$(messages)" 'E(37|162|948)'
  has "$how: the change is on screen" "$(screen)" 'precious'
  eq "$how: the sidebar is still there" "$(sidebars)" "1"
  eq "$how: cursor in the editor" "$(in_sidebar)" "false"
  cmdline ':q!'; ends "$how, then :q! quits"
  eq "$how: the file on disk is unchanged" "$(cat "$TMP/repo/one.lua")" "local a = 1"
done
fresh 'one.lua'; edit_line 'precious'; space Q; ends "Space Q discards and quits"

fresh 'one.lua two.lua'; edit_line 'precious'; one="$(bufnr_of one.lua)"
cmdline ':bnext'; settle; cmdline ':q'; settle; dismiss
eq "hidden change, :q: still running" "$(remote '1 + 1')" "2"
eq "hidden change: kept" "$(buf_state "$one")" "true true precious"
eq "hidden change: one sidebar" "$(sidebars)" "1"
cmdline ':qa!'

section "closing is not quitting"
fresh 'one.lua'; cmdline ':vsplit'; settle; cmdline ':q'; settle
eq "splits: :q closes one" "$(editors) $(sidebars)" "1 1"
cmdline ':qa!'
fresh 'one.lua'; space e; cmdline ':q'; settle
eq "from the sidebar: :q closes only it" "$(editors) $(sidebars)" "1 0"
cmdline ':qa!'
fresh 'one.lua'; cmdline ':bdelete'; settle
eq ":bdelete on the only file keeps Neovim" "$(remote '1 + 1')" "2"
eq ":bdelete: an editor and the sidebar" "$(editors) $(sidebars)" "1 1"
eq ":bdelete: cursor in the editor" "$(in_sidebar)" "false"
cmdline ':q'; ends ":bdelete, then :q quits"
fresh 'one.lua two.lua'; cmdline ':bdelete'; settle
eq ":bdelete shows the other file" "$(editors) $(sidebars) $(current_name)" "1 1 two.lua"
cmdline ':qa!'
fresh 'one.lua'; edit_line 'precious'; one="$(bufnr_of one.lua)"; cmdline ':close'; settle
eq ":close with a change keeps it in view" "$(editors) $(current_name)" "1 one.lua"
eq ":close: change kept" "$(buf_state "$one")" "true true precious"
cmdline ':qa!'
fresh 'one.lua'; cmdline ':help'; settle; cmdline ':wincmd j'; settle; cmdline ':q'; settle
if alive; then eq "help open: never only a sidebar" "$([ "$(editors)" -ge 1 ] && echo ok)" "ok"; else pass "help open: never only a sidebar"; fi
cmdline ':qa!'
fresh 'one.lua'; cmdline ':tabnew two.lua'; cmdline ':tabprevious'; settle; cmdline ':q'; settle
eq "two tabs: :q leaves no sidebar-only tab" "$(remote 'vim.fn.tabpagenr("$")') $(editors) $(current_name)" "1 1 two.lua"
cmdline ':qa!'

section "shortcuts are unchanged"
cat > "$TMP/maps.lua" <<'LUA'
local want = {
  { "n", "<Space>w", ":w<CR>" }, { "n", "<Space>q", ":q<CR>" }, { "n", "<Space>Q", ":q!<CR>" },
  { "n", "<Space>n", ":NvimTreeToggle<CR>" }, { "n", "<Space>e", ":NvimTreeFocus<CR>" },
  { "n", "<Space>ff", "<lua>" }, { "n", "<Space>fg", "<lua>" }, { "n", "<Space>fb", "<lua>" },
  { "n", "<Space>fh", "<lua>" },
  { "n", "<C-h>", "<C-w>h" }, { "n", "<C-j>", "<C-w>j" }, { "n", "<C-k>", "<C-w>k" }, { "n", "<C-l>", "<C-w>l" },
  { "n", "<M-h>", "<cmd>TmuxNavigateLeft<cr>" }, { "n", "<M-j>", "<cmd>TmuxNavigateDown<cr>" },
  { "n", "<M-k>", "<cmd>TmuxNavigateUp<cr>" }, { "n", "<M-l>", "<cmd>TmuxNavigateRight<cr>" },
  { "n", "<Up>", "<Nop>" }, { "n", "<Down>", "<Nop>" }, { "n", "<Left>", "<Nop>" }, { "n", "<Right>", "<Nop>" },
  { "n", "s", "<Plug>(leap)" }, { "n", "S", "<Plug>(leap-from-window)" },
  { "x", "s", "<Plug>(leap-forward)" },
  -- vim-surround and leap both want S in visual mode, and which one wins changes
  -- from start to start (plugins load in no fixed order); that is as before
  { "x", "S", "<Plug>VSurround", "<Plug>(leap-backward)" },
  { "v", "<", "<gv" }, { "v", ">", ">gv" }, { "n", "<Space>/", ":Commentary<CR>" }, { "v", "<Space>/", ":Commentary<CR>" },
}
for _, w in ipairs(want) do
  local m = vim.fn.maparg(w[2], w[1], false, true)
  local got = m.callback and "<lua>" or m.rhs or "(none)"
  if got:lower() ~= w[3]:lower() and got:lower() ~= (w[4] or w[3]):lower() then
    io.stdout:write(w[1] .. " " .. w[2] .. " is " .. got .. ", not " .. w[3] .. "\n")
  end
end
LUA
out="$(lua_file "$TMP/maps.lua")"
if [ -z "$out" ]; then pass "all 29 mappings as before"
else while IFS= read -r line; do fail "shortcut: $line"; done <<<"$out"; fi

echo ""
echo "────────────────────────────────"
echo "  passed: $PASS  failed: $FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
