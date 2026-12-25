#!/usr/bin/env bash
# test-tmux-config.sh — unit tests for tmux-config.sh TUI functions
# Sources tmux-config.sh in TMUX_CONFIG_SOURCE_ONLY=1 mode to test functions directly.
# Only tests TUI logic; does not install tmux or modify live configs.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass()    { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail()    { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

# Source the script in test mode — runs no install logic, just defines functions
TMUX_CONFIG_SOURCE_ONLY=1 . "$REPO_ROOT/setup/tmux-config.sh"

# ── write_plugins_conf ────────────────────────────────────────────────────────
section "write_plugins_conf"

# Test: persistence enabled → resurrect + continuum declared
ENABLED=(mouse vim_nav vi_copy clipboard clock persistence)
DISABLED=(smart_scroll nowplaying border_labels)
declare -A VARIANTS=()
PLUGINS_CONF_OUT=""
DRY_RUN=true
write_plugins_conf

if echo "$PLUGINS_CONF_OUT" | grep -q "tmux-resurrect"; then
  pass "persistence enabled: tmux-resurrect declared"
else
  fail "persistence enabled: tmux-resurrect missing"
fi

if echo "$PLUGINS_CONF_OUT" | grep -q "@continuum-save-interval"; then
  pass "persistence enabled: continuum options present"
else
  fail "persistence enabled: continuum options missing"
fi

# Test: persistence disabled → header comment only, no plugin lines
ENABLED=(mouse vim_nav)
DISABLED=(persistence)
PLUGINS_CONF_OUT=""
write_plugins_conf

if echo "$PLUGINS_CONF_OUT" | grep -q "tmux-resurrect"; then
  fail "persistence disabled: should not contain tmux-resurrect"
else
  pass "persistence disabled: tmux-resurrect correctly absent"
fi

# ── write_local_conf — non-status-bar sections ────────────────────────────────
section "write_local_conf: prefix, mouse, nav, copy, clipboard, scrollback, borders"

_test_local_conf() {
  LOCAL_CONF_OUT=""
  write_local_conf
  echo "$LOCAL_CONF_OUT"
}

# Test: prefix Ctrl+b — override written
ENABLED=(mouse vim_nav vi_copy clipboard clock persistence)
DISABLED=(smart_scroll nowplaying border_labels)
declare -A VARIANTS=([prefix]="C-b" [border_style]="double" [statusbar_style]="themed" [scrollback]="10000" [copy_cmd]="pbcopy" [clock_pos]="right")
DRY_RUN=true; DOTFILES_OS="macos"
out="$(_test_local_conf)"
if echo "$out" | grep -q "set -g prefix C-b"; then pass "prefix C-b: override written"; else fail "prefix C-b: override missing"; fi
if echo "$out" | grep -q "unbind C-a"; then pass "prefix C-b: unbind C-a written"; else fail "prefix C-b: unbind C-a missing"; fi

# Test: prefix Ctrl+a (default) — no prefix lines
VARIANTS[prefix]="C-a"
out="$(_test_local_conf)"
if echo "$out" | grep -q "set -g prefix"; then fail "prefix C-a: should not write prefix override"; else pass "prefix C-a: no override written"; fi

# Test: mouse disabled
ENABLED=()
DISABLED=(mouse smart_scroll nowplaying border_labels)
VARIANTS[prefix]="C-a"
out="$(_test_local_conf)"
if echo "$out" | grep -q "set -g mouse off"; then pass "mouse disabled: written"; else fail "mouse disabled: missing"; fi

# Test: vim nav disabled
DISABLED=(vim_nav smart_scroll nowplaying border_labels)
ENABLED=(mouse vi_copy clipboard clock persistence)
out="$(_test_local_conf)"
if echo "$out" | grep -q "unbind h"; then pass "vim nav disabled: unbind written"; else fail "vim nav disabled: unbind missing"; fi

# Test: scrollback 50000
ENABLED=(mouse vim_nav vi_copy clipboard clock persistence)
DISABLED=(smart_scroll nowplaying border_labels)
VARIANTS[scrollback]="50000"
out="$(_test_local_conf)"
if echo "$out" | grep -q "history-limit 50000"; then pass "scrollback 50000: written"; else fail "scrollback 50000: missing"; fi

# Test: scrollback 0 (unlimited)
VARIANTS[scrollback]="0"
out="$(_test_local_conf)"
if echo "$out" | grep -q "history-limit 0"; then pass "scrollback unlimited: written"; else fail "scrollback unlimited: missing"; fi

# Test: scrollback 10000 (default) — no override
VARIANTS[scrollback]="10000"
out="$(_test_local_conf)"
if echo "$out" | grep -q "history-limit"; then fail "scrollback 10000: should not write override"; else pass "scrollback 10000: no override"; fi

# Test: border style single
VARIANTS[border_style]="single"
out="$(_test_local_conf)"
if echo "$out" | grep -q "pane-border-lines single"; then pass "border single: written"; else fail "border single: missing"; fi

# Test: border style heavy
VARIANTS[border_style]="heavy"
out="$(_test_local_conf)"
if echo "$out" | grep -q "pane-border-lines heavy"; then pass "border heavy: written"; else fail "border heavy: missing"; fi

# Test: border style double (default) — no override
VARIANTS[border_style]="double"
out="$(_test_local_conf)"
if echo "$out" | grep -q "pane-border-lines"; then fail "border double: should not write override"; else pass "border double: no override"; fi

# Test: border labels disabled
DISABLED=(border_labels smart_scroll nowplaying)
out="$(_test_local_conf)"
if echo "$out" | grep -q "pane-border-status off"; then pass "border labels disabled: written"; else fail "border labels disabled: missing"; fi

# Test: Linux clipboard always written (override pbcopy from base)
DOTFILES_OS="linux"
ENABLED=(mouse vim_nav vi_copy clipboard clock persistence)
DISABLED=(smart_scroll nowplaying border_labels)
VARIANTS[copy_cmd]="xclip"
VARIANTS[border_style]="double"; VARIANTS[scrollback]="10000"; VARIANTS[prefix]="C-a"
out="$(_test_local_conf)"
if echo "$out" | grep -q "xclip"; then pass "linux: clipboard written with xclip"; else fail "linux: xclip missing"; fi

# Test: clipboard disabled
DOTFILES_OS="macos"
DISABLED=(clipboard smart_scroll nowplaying border_labels)
ENABLED=(mouse vim_nav vi_copy clock persistence)
out="$(_test_local_conf)"
if echo "$out" | grep -q "unbind -T copy-mode-vi y"; then pass "clipboard disabled: unbind written"; else fail "clipboard disabled: unbind missing"; fi

# ── write_local_conf — status bar ─────────────────────────────────────────────
section "write_local_conf: status bar"

_sb() {
  ENABLED=(mouse vim_nav vi_copy clipboard clock persistence "$@")
  DISABLED=(smart_scroll border_labels)
  VARIANTS[prefix]="${VARIANTS[prefix]:-C-a}"
  VARIANTS[border_style]="${VARIANTS[border_style]:-double}"
  VARIANTS[scrollback]="${VARIANTS[scrollback]:-10000}"
  VARIANTS[copy_cmd]="${VARIANTS[copy_cmd]:-pbcopy}"
  VARIANTS[statusbar_style]="${VARIANTS[statusbar_style]:-themed}"
  VARIANTS[clock_pos]="${VARIANTS[clock_pos]:-right}"
  LOCAL_CONF_OUT=""
  DRY_RUN=true
  DOTFILES_OS="macos"
  write_local_conf
  echo "$LOCAL_CONF_OUT"
}

# Minimal style
VARIANTS[statusbar_style]="minimal"
out="$(_sb)"
if echo "$out" | grep -q 'status-left " #S "'; then pass "minimal: plain status-left"; else fail "minimal: plain status-left missing"; fi
if echo "$out" | grep -q 'status-right " %H:%M "'; then pass "minimal: plain status-right"; else fail "minimal: plain status-right missing"; fi

# Both right (base default) — no status bar override written
declare -A VARIANTS=()
VARIANTS[nowplaying_pos]="right"; VARIANTS[clock_pos]="right"
out="$(_sb nowplaying)"
if echo "$out" | grep -q "status-left "; then fail "both right: should not write status-bar override"; else pass "both right: no override"; fi

# Now-playing left, clock right
VARIANTS[nowplaying_pos]="left"
out="$(_sb nowplaying)"
if echo "$out" | grep -q '@seg_nowplaying'; then pass "np-left: now-playing in status-left"; else fail "np-left: now-playing missing from status-left"; fi
if echo "$out" | grep -q '@seg_clock'; then pass "np-left: clock present"; else fail "np-left: clock missing"; fi

# Now-playing right, clock left
VARIANTS[nowplaying_pos]="right"; VARIANTS[clock_pos]="left"
out="$(_sb nowplaying)"
if echo "$out" | grep -q '@seg_clock'; then pass "clock-left: clock present in output"; else fail "clock-left: clock missing"; fi

# Both left
VARIANTS[nowplaying_pos]="left"; VARIANTS[clock_pos]="left"
out="$(_sb nowplaying)"
if echo "$out" | grep -q 'status-right ""'; then pass "both-left: status-right cleared"; else fail "both-left: status-right not cleared"; fi

# Nowplaying disabled, clock right (default)
declare -A VARIANTS=()
VARIANTS[nowplaying_pos]="right"; VARIANTS[clock_pos]="right"
out="$(_sb)"
if echo "$out" | grep -q '@seg_nowplaying'; then fail "np-off clock-right: now-playing should be absent"; else pass "np-off clock-right: now-playing absent"; fi
if echo "$out" | grep -q '@seg_clock'; then pass "np-off clock-right: clock present"; else fail "np-off clock-right: clock missing"; fi

# Nowplaying disabled, clock left
VARIANTS[clock_pos]="left"
out="$(_sb)"
if echo "$out" | grep -q '@seg_clock'; then pass "np-off clock-left: clock present"; else fail "np-off clock-left: clock missing"; fi
if echo "$out" | grep -q 'status-right ""'; then pass "np-off clock-left: status-right cleared"; else fail "np-off clock-left: status-right not cleared"; fi

# ── fzf fallback presets ──────────────────────────────────────────────────────
section "fzf fallback: preset key mappings"

ENABLED=(); DISABLED=()
_apply_preset "full"
if is_enabled "mouse"; then pass "full preset: mouse enabled"; else fail "full preset: mouse disabled"; fi
if is_enabled "persistence"; then pass "full preset: persistence enabled"; else fail "full preset: persistence missing"; fi

ENABLED=(); DISABLED=()
_apply_preset "minimal"
if is_enabled "mouse"; then pass "minimal preset: mouse enabled"; else fail "minimal preset: mouse disabled"; fi
if is_enabled "persistence"; then fail "minimal preset: persistence should be disabled"; else pass "minimal preset: persistence disabled"; fi
if is_enabled "border_labels"; then fail "minimal preset: border_labels should be disabled"; else pass "minimal preset: border_labels disabled"; fi

# ── plugins ──────────────────────────────────────────────────────────────────
section "install_tmux_plugins"
PT="$(mktemp -d)"
for n in tpm tmux-resurrect tmux-continuum; do git init -q "$PT/src/$n"; git -C "$PT/src/$n" -c user.name=t -c user.email=t@e commit -q --allow-empty -m x; done
mkdir -p "$PT/home"
printf "set -g @plugin 'tmux-plugins/tmux-resurrect'\nset -g @plugin 'tmux-plugins/tmux-continuum'\n" > "$PT/home/.tmux.conf.plugins"
( HOME="$PT/home" TMUX_PLUGIN_BASE="file://$PT/src" DRY_RUN=false; install_tmux_plugins >/dev/null )
if [ -d "$PT/home/.tmux/plugins/tmux-resurrect/.git" ] && [ -d "$PT/home/.tmux/plugins/tmux-continuum/.git" ]; then
  pass "the named plugins are downloaded"; else fail "plugins were not downloaded"; fi
if ( HOME="$PT/home2" TMUX_PLUGIN_BASE=/nonexistent DRY_RUN=false; install_tmux_plugins >/dev/null ); then
  pass "no network only warns"; else fail "a failed download stops the script"; fi
if grep -qE "^source-file -q ~/.tmux.conf.plugins$" "$REPO_ROOT/config/tmux.conf"; then
  pass "tmux.conf sources the plugin list where TPM can see it"; else fail "TPM cannot see the plugin list"; fi
if [ "$(stat -f '%Lp' "$PT/home/.local/share/tmux/resurrect")" = 700 ]; then
  pass "snapshots are readable by you only"; else fail "snapshot folder is open to others"; fi
# even an older generated file that says "on" ends up off
printf "set -g @resurrect-capture-pane-contents 'on'\n" > "$PT/home/.tmux.conf.plugins"
if command -v tmux >/dev/null 2>&1; then
  grep -v "^run \|tpm" "$REPO_ROOT/config/tmux.conf" > "$PT/tmux.conf"
  seen="$(unset TMUX; HOME="$PT/home" tmux -L "cap-$$" -f "$PT/tmux.conf" new-session -d \; show -gqv @resurrect-capture-pane-contents 2>/dev/null)"
  HOME="$PT/home" tmux -L "cap-$$" kill-server 2>/dev/null
  if [ "$seen" = off ]; then pass "screen contents are never saved"; else fail "capture-pane-contents is '$seen'"; fi
fi
if ( ENABLED=(persistence); DRY_RUN=true; write_plugins_conf ) | grep -q "capture-pane-contents 'off'"; then
  pass "the generated list says off"; else fail "the generated list does not say off"; fi
rm -rf "$PT"

# ── variant_stage defaults ────────────────────────────────────────────────────
section "variant_stage: defaults"

# When called non-interactively (stdin redirected from /dev/null), select
# returns immediately. We can't test the interactive menus, but we can
# verify defaults are set correctly when user presses Enter on each.
# Instead, test that VARIANTS is populated with sensible defaults by
# calling _set_variant_defaults directly.
declare -A VARIANTS=()
_set_variant_defaults
if [ "${VARIANTS[prefix]:-}" = "C-a" ]; then pass "default prefix C-a"; else fail "default prefix not C-a: ${VARIANTS[prefix]:-unset}"; fi
if [ "${VARIANTS[border_style]:-}" = "double" ]; then pass "default border double"; else fail "default border: ${VARIANTS[border_style]:-unset}"; fi
if [ "${VARIANTS[statusbar_style]:-}" = "themed" ]; then pass "default statusbar themed"; else fail "default statusbar: ${VARIANTS[statusbar_style]:-unset}"; fi
if [ "${VARIANTS[scrollback]:-}" = "10000" ]; then pass "default scrollback 10000"; else fail "default scrollback: ${VARIANTS[scrollback]:-unset}"; fi
if [ "${VARIANTS[copy_cmd]:-}" = "auto" ]; then pass "default copy_cmd auto"; else fail "default copy_cmd: ${VARIANTS[copy_cmd]:-unset}"; fi
if [ "${VARIANTS[clock_pos]:-}" = "right" ]; then pass "default clock_pos right"; else fail "default clock_pos: ${VARIANTS[clock_pos]:-unset}"; fi
if [ "${VARIANTS[nowplaying_pos]:-}" = "right" ]; then pass "default nowplaying_pos right"; else fail "default nowplaying_pos: ${VARIANTS[nowplaying_pos]:-unset}"; fi

# ── end-to-end: dry-run output ────────────────────────────────────────────────
section "end-to-end dry-run"

# Simulate a non-interactive run to verify no writes happen
before_local="$(cat "$HOME/.tmux.conf.local" 2>/dev/null | md5 || echo 'absent')"
before_plugins="$(cat "$HOME/.tmux.conf.plugins" 2>/dev/null | md5 || echo 'absent')"

# Call write_local_conf + write_plugins_conf directly in dry-run mode
ENABLED=(mouse vim_nav vi_copy clipboard clock persistence)
DISABLED=(smart_scroll nowplaying border_labels)
declare -A VARIANTS=([prefix]="C-a" [border_style]="double" [statusbar_style]="themed" \
                     [scrollback]="10000" [copy_cmd]="pbcopy" [clock_pos]="right" [nowplaying_pos]="right")
DRY_RUN=true; DOTFILES_OS="macos"
LOCAL_CONF_OUT=""; PLUGINS_CONF_OUT=""
write_local_conf >/dev/null 2>&1 || true
write_plugins_conf >/dev/null 2>&1 || true

after_local="$(cat "$HOME/.tmux.conf.local" 2>/dev/null | md5 || echo 'absent')"
after_plugins="$(cat "$HOME/.tmux.conf.plugins" 2>/dev/null | md5 || echo 'absent')"

if [ "$before_local" = "$after_local" ]; then pass "dry-run: ~/.tmux.conf.local unchanged"; else fail "dry-run: ~/.tmux.conf.local was modified!"; fi
if [ "$before_plugins" = "$after_plugins" ]; then pass "dry-run: ~/.tmux.conf.plugins unchanged"; else fail "dry-run: ~/.tmux.conf.plugins was modified!"; fi

# ── tmux.conf: keyboard-first bindings ────────────────────────────────────────
section "tmux.conf: keyboard-first bindings"

if ! command -v tmux >/dev/null 2>&1; then
  echo "  ! tmux not installed — skipping live binding checks"
else
  KF_SOCK="kf-test-$$"
  KF_CONF="$(mktemp)"
  # Everything above the plugin section: no TPM, no network, no session restore
  sed '/^# Plugins (TPM)/,$d' "$REPO_ROOT/config/tmux.conf" > "$KF_CONF"
  tmux -L "$KF_SOCK" -f /dev/null new-session -d -s kf -x 80 -y 24 -c "$REPO_ROOT"

  if kf_err="$(tmux -L "$KF_SOCK" source-file "$KF_CONF" 2>&1)"; then
    pass "tmux.conf loads without errors"
  else
    fail "tmux.conf load error: $kf_err"
  fi

  kf_root="$(tmux -L "$KF_SOCK" list-keys -T root)"
  kf_prefix="$(tmux -L "$KF_SOCK" list-keys -T prefix)"

  for k in h j k l; do
    if echo "$kf_root" | grep -qE -- "-T root +M-$k +if-shell -F .*send-keys M-$k.*select-pane"; then
      pass "Option+$k: bound without prefix, passes through to vim"
    else
      fail "Option+$k: binding missing or wrong"
    fi
    if echo "$kf_prefix" | grep -qE -- "-T prefix +$k +select-pane"; then
      pass "prefix $k: original pane navigation still bound"
    else
      fail "prefix $k: original pane navigation was lost"
    fi
  done

  for k in H J K L; do
    if echo "$kf_prefix" | grep -qE -- "-r +-T prefix +$k +resize-pane -[LDUR] 5"; then
      pass "prefix $k: repeatable resize"
    else
      fail "prefix $k: resize binding missing or not repeatable"
    fi
  done

  if echo "$kf_prefix" | grep -qE -- "-T prefix +f +.*tmux-sessionizer\.sh"; then pass "prefix f: sessionizer"; else fail "prefix f: sessionizer binding missing"; fi
  if echo "$kf_prefix" | grep -qE -- "-T prefix +: +if-shell .*tmux-command-box\.sh.*command-prompt"; then
    pass "prefix : opens the command box, falling back to the built-in prompt"
  else
    fail "prefix : command box binding missing or has no fallback"
  fi
  if echo "$kf_prefix" | grep -qE -- "-T prefix +C-p +command-prompt"; then
    pass "prefix Ctrl-p: built-in prompt still reachable"
  else
    fail "prefix Ctrl-p: built-in prompt binding missing"
  fi

  # -EE keeps the popup open when the command fails, so its error message can be read
  for k in f g; do
    if echo "$kf_prefix" | grep -qE -- "-T prefix +$k +display-popup (-EE|-E -E) "; then
      pass "prefix $k: popup stays open on failure"
    else
      fail "prefix $k: popup closes on failure, hiding the error"
    fi
  done
  if echo "$kf_prefix" | grep -qE -- "-T prefix +g +.*lazygit"; then pass "prefix g: lazygit"; else fail "prefix g: lazygit binding missing"; fi

  if [ "$(tmux -L "$KF_SOCK" show -gv mouse)" = "on" ]; then pass "mouse is on by default"; else fail "mouse default changed"; fi
  if echo "$kf_prefix" | grep -qE -- "-T prefix +m +set-option -g mouse"; then pass "prefix m: mouse toggle"; else fail "prefix m: mouse toggle binding missing"; fi

  # Window labels: the directory by default, the window name once it is set by hand
  kf_dir="$(basename "$REPO_ROOT")"
  for fmt in window-status-format window-status-current-format; do
    if tmux -L "$KF_SOCK" display -p -t kf "#{E:$fmt}" | grep -qF " 0 $kf_dir "; then
      pass "$fmt: shows the directory by default"
    else
      fail "$fmt: default label is not the directory: $(tmux -L "$KF_SOCK" display -p -t kf "#{E:$fmt}")"
    fi
  done
  tmux -L "$KF_SOCK" rename-window -t kf build
  for fmt in window-status-format window-status-current-format; do
    if tmux -L "$KF_SOCK" display -p -t kf "#{E:$fmt}" | grep -qF " 0 build "; then
      pass "$fmt: shows the window name once it is set"
    else
      fail "$fmt: a renamed window is not shown by name: $(tmux -L "$KF_SOCK" display -p -t kf "#{E:$fmt}")"
    fi
  done

  tmux -L "$KF_SOCK" kill-server 2>/dev/null || true
  rm -f "$KF_CONF"
fi


# ── Overrides follow the theme ────────────────────────────────────────────────
section "status overrides use the theme's segments"
for np in on off; do for cl in on off; do for npp in left right; do for clp in left right; do
  out="$(
    TMUX_CONFIG_SOURCE_ONLY=1 . "$REPO_ROOT/setup/tmux-config.sh"
    declare -gA VARIANTS; VARIANTS[statusbar_style]=themed; VARIANTS[nowplaying_pos]=$npp; VARIANTS[clock_pos]=$clp
    ENABLED=(); [ $np = on ] && ENABLED+=(nowplaying); [ $cl = on ] && ENABLED+=(clock)
    LOCAL_CONF_OUT=""; _write_local_status_bar; printf '%s' "$LOCAL_CONF_OUT")"
  if grep -qE '#[0-9a-fA-F]{6}|now-playing\.sh|%H' <<<"$out"; then fail "$np/$cl $npp/$clp: holds its own colours or commands"
  else pass "$np/$cl $npp/$clp: only segment names"; fi
done; done; done; done

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
echo ""

[ "$FAIL" -eq 0 ]
