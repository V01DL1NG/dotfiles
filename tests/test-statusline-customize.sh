#!/usr/bin/env bash
# test-statusline-customize.sh — test suite for statusline-customize.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
PASS=0; FAIL=0

pass() { echo "  ✓ $1"; PASS=$((PASS + 1)); }
fail() { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
section() { echo ""; echo "── $1"; }

# ── Syntax ────────────────────────────────────────────────────────────────────
section "Syntax"

if bash -n "$REPO_ROOT/setup/statusline-customize.sh" 2>/dev/null; then
  pass "bash -n statusline-customize.sh"
else
  fail "bash -n statusline-customize.sh — syntax error"
fi

if python3 -c "import json; json.load(open('$REPO_ROOT/config/statusline-skeleton-config.json'))" 2>/dev/null; then
  pass "statusline-skeleton-config.json valid JSON"
else
  fail "statusline-skeleton-config.json invalid JSON"
fi

# ── Assembler ─────────────────────────────────────────────────────────────────
section "Assembler"

# shellcheck disable=SC1091  # statusline-customize.sh not specified as input
STATUSLINE_CUSTOMIZE_SOURCE_ONLY=1 . "$REPO_ROOT/setup/statusline-customize.sh"

TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST"' EXIT

# skeleton config → output passes bash -n
generate_statusline "$REPO_ROOT/config/statusline-skeleton-config.json" "$TMPDIR_TEST/out1.sh"
if bash -n "$TMPDIR_TEST/out1.sh" 2>/dev/null; then
  pass "assembler: skeleton config produces valid bash"
else
  fail "assembler: skeleton config output has syntax error"
fi

# ctx + warn_threshold 20 → output contains "20"
cat > "$TMPDIR_TEST/cfg_ctx.json" << 'EOF'
{
  "segments": ["ctx"],
  "segment_config": {
    "ctx": { "warn_threshold": 20, "color": "cyan", "warn_color": "red" }
  },
  "palette": {
    "fg": "#EFDCF9", "accent": "#69307A", "cyan": "#7FD5EA",
    "yellow": "#E4F34A", "dim": "#4c1f5e", "red": "#FF3C3C", "lavender": "#341948"
  }
}
EOF
generate_statusline "$TMPDIR_TEST/cfg_ctx.json" "$TMPDIR_TEST/out_ctx.sh"
if grep -q "20" "$TMPDIR_TEST/out_ctx.sh"; then
  pass "assembler: warn_threshold 20 baked into output"
else
  fail "assembler: warn_threshold 20 not found in output"
fi

# segments ["model","path"] → model code block before path code block
cat > "$TMPDIR_TEST/cfg_order.json" << 'EOF'
{
  "segments": ["model", "path"],
  "segment_config": {
    "model": { "color": "dim" },
    "path":  { "max_depth": 3, "color": "fg" }
  },
  "palette": {
    "fg": "#EFDCF9", "accent": "#69307A", "cyan": "#7FD5EA",
    "yellow": "#E4F34A", "dim": "#4c1f5e", "red": "#FF3C3C", "lavender": "#341948"
  }
}
EOF
generate_statusline "$TMPDIR_TEST/cfg_order.json" "$TMPDIR_TEST/out_order.sh"
model_line=$(grep -n "# model" "$TMPDIR_TEST/out_order.sh" | head -1 | cut -d: -f1)
path_line=$(grep -n "# path" "$TMPDIR_TEST/out_order.sh" | head -1 | cut -d: -f1)
if [ -n "$model_line" ] && [ -n "$path_line" ] && [ "$model_line" -lt "$path_line" ]; then
  pass "assembler: model appears before path when ordered [model, path]"
else
  fail "assembler: segment order not respected (model_line=$model_line path_line=$path_line)"
fi

# git disabled → no git code in output
cat > "$TMPDIR_TEST/cfg_nopath.json" << 'EOF'
{
  "segments": ["model"],
  "segment_config": {
    "model": { "color": "dim" }
  },
  "palette": {
    "fg": "#EFDCF9", "accent": "#69307A", "cyan": "#7FD5EA",
    "yellow": "#E4F34A", "dim": "#4c1f5e", "red": "#FF3C3C", "lavender": "#341948"
  }
}
EOF
generate_statusline "$TMPDIR_TEST/cfg_nopath.json" "$TMPDIR_TEST/out_nopath.sh"
if ! grep -q "# git" "$TMPDIR_TEST/out_nopath.sh" 2>/dev/null; then
  pass "assembler: git absent when not in segments"
else
  fail "assembler: git code found even though git not in segments"
fi

# ── Preview smoke test ────────────────────────────────────────────────────────
section "Preview smoke test"

MOCK_JSON='{"workspace":{"current_dir":"/Users/demo/code/dotfiles"},"model":{"display_name":"claude-sonnet-4-6"},"context_window":{"remaining_percentage":84},"rate_limits":{"five_hour":{"used_percentage":42}},"vim":{"mode":"INSERT"}}'
generate_statusline "$REPO_ROOT/config/statusline-skeleton-config.json" "$TMPDIR_TEST/preview.sh"
if echo "$MOCK_JSON" | bash "$TMPDIR_TEST/preview.sh" >/dev/null 2>&1; then
  pass "preview: skeleton config renders without error"
else
  fail "preview: skeleton config render failed"
fi

# ── Text from outside is not read as escape codes ─────────────────────────────
section "Hostile text"

# a folder name with a real escape sequence (sets the terminal title), one with a
# literal backslash sequence, and a model name that clears the screen
HOSTILE="$TMPDIR_TEST/hostile.json"
printf '%s' '{"workspace":{"current_dir":"/tmp/a\u001b]0;pwned\u0007b\\033[31mred"},"model":{"display_name":"M\u001b[2Jx"},"mode":"plan"}' > "$HOSTILE"
raw="$TMPDIR_TEST/hostile.out"
bash "$TMPDIR_TEST/preview.sh" < "$HOSTILE" > "$raw" 2>/dev/null
# every real escape byte must start a colour code (ESC [ 38;2; …) or the reset (ESC [ 0 m)
all="$(LC_ALL=C tr -cd '\033' < "$raw" | wc -c | tr -d ' ')"
safe="$(LC_ALL=C grep -a -o -E $'\033\\[(38;2;|0m)' "$raw" | wc -l | tr -d ' ')"
if [ "$all" -gt 0 ] && [ "$all" = "$safe" ]; then pass "only colour codes reach the terminal"; else fail "an escape sequence from a name got through ($safe of $all are colours)"; fi
if [ "$(LC_ALL=C tr -cd '\007' < "$raw" | wc -c | tr -d ' ')" = 0 ]; then pass "no bell (the end of a title sequence) is sent"; else fail "a bell byte from a name got through"; fi
if bash "$TMPDIR_TEST/preview.sh" < "$HOSTILE" 2>/dev/null | grep -qF '\033[31mred'; then pass "a literal \\033 in a name stays text"; else fail "a literal \\033 in a name was changed"; fi
if grep -q -E "python3 -([c]|[[:space:]])" "$REPO_ROOT/setup/statusline-customize.sh" "$REPO_ROOT/setup/font-config.sh"; then fail "python3 runs without -I"; else pass "every python3 call is isolated (-I)"; fi

# ── First-run skeleton copy ───────────────────────────────────────────────────
section "First-run skeleton copy"

CUSTOM_CONFIG_PATH="$TMPDIR_TEST/statusline-config.json"
SKELETON_PATH="$REPO_ROOT/config/statusline-skeleton-config.json"

# ensure_config should copy skeleton when config absent
ensure_config "$CUSTOM_CONFIG_PATH" "$SKELETON_PATH"
if [ -f "$CUSTOM_CONFIG_PATH" ]; then
  if diff -q "$SKELETON_PATH" "$CUSTOM_CONFIG_PATH" >/dev/null 2>&1; then
    pass "first-run: config created from skeleton"
  else
    fail "first-run: config created but differs from skeleton"
  fi
else
  fail "first-run: config not created"
fi

# ensure_config should NOT overwrite existing config
echo '{"existing":true}' > "$CUSTOM_CONFIG_PATH"
ensure_config "$CUSTOM_CONFIG_PATH" "$SKELETON_PATH"
if grep -q '"existing"' "$CUSTOM_CONFIG_PATH"; then
  pass "first-run: existing config not overwritten"
else
  fail "first-run: existing config was overwritten"
fi

# ── Arg parsing ───────────────────────────────────────────────────────────────
section "Arg parsing"

# Use isolated config/output paths so tests never write to real files
if STATUSLINE_CONFIG_PATH="$TMPDIR_TEST/arg-test-config.json" \
  bash "$REPO_ROOT/setup/statusline-customize.sh" --status </dev/null >/dev/null 2>&1; then pass "--status exits 0"; else fail "--status exits non-zero"; fi

if STATUSLINE_CONFIG_PATH="$TMPDIR_TEST/arg-test-config.json" \
STATUSLINE_OUTPUT_PATH="$TMPDIR_TEST/arg-test-output.sh" \
  bash "$REPO_ROOT/setup/statusline-customize.sh" --generate </dev/null >/dev/null 2>&1; then pass "--generate exits 0"; else fail "--generate exits non-zero"; fi

if bash "$REPO_ROOT/setup/statusline-customize.sh" --badflag </dev/null >/dev/null 2>&1; then fail "--badflag should exit non-zero"; else pass "--badflag exits non-zero"; fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "────────────────────────────────"
printf "  passed: %d  failed: %d\n" "$PASS" "$FAIL"
echo "────────────────────────────────"
[ "$FAIL" -eq 0 ]
