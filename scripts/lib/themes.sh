# shellcheck shell=bash
# scripts/lib/themes.sh — colour sets and styles, and the files built from them.
# Source this; do not run. Must work on bash 3.2.
#
# <root> is the repo directory. A colour set is themes/colours/<name>.conf. Config
# templates hold placeholders: @key@ is a value, @key:hex@ the value without "#",
# @key:iterm@ the three colour components iTerm2 wants.

THEME_COLOUR_KEYS="bg panel line slab match select deco muted soft text accent accent2
on_accent accent_soft accent2_soft string number good warning error cursor url
diff_add diff_change diff_delete diff_text color0 color1 color2 color3 color4 color5
color6 color7 color8 color9 color10 color11 color12 color13 color14 color15"

# theme_get <file> <key> — the text after the first "=". The file is read, never
# executed. Prints nothing if the key or the file is absent.
theme_get() {
  [ -f "$1" ] || return 0
  THEME_KEY="$2" awk '
    BEGIN { prefix = ENVIRON["THEME_KEY"] "=" }
    index($0, prefix) == 1 {
      value = substr($0, length(prefix) + 1); sub(/\r+$/, "", value)
      print value; exit
    }
  ' "$1"
}

_theme_name_ok() {
  local LC_ALL=C
  local re='^[a-z0-9][a-z0-9-]*$'
  [[ "$1" =~ $re ]]
}

# theme_colour_exists <root> <name>
theme_colour_exists() {
  _theme_name_ok "$2" && [ -f "$1/themes/colours/$2.conf" ]
}

# _theme_ordered — "name file" lines in, names out: by the "order" key, then name
_theme_ordered() {
  local name file order
  while read -r name file; do
    order="$(theme_get "$file" order)"
    case "$order" in ''|*[!0-9]*) order=999999999 ;; esac
    printf '%s %s\n' "$order" "$name"
  done | LC_ALL=C sort -k1,1n -k2,2 | awk '{print $2}'
}

# theme_colour_list <root>
theme_colour_list() {
  local file name
  for file in "$1"/themes/colours/*.conf; do
    name="${file##*/}"; name="${name%.conf}"
    theme_colour_exists "$1" "$name" || continue
    printf '%s %s\n' "$name" "$file"
  done | _theme_ordered
}

# theme_colour_vars <root> <name> — "key=#rrggbb" for every colour. On a missing
# or invalid one: says which on stderr, prints nothing, returns 1.
theme_colour_vars() {
  if ! theme_colour_exists "$1" "$2"; then
    echo "colour set '$2': not found (no themes/colours/$2.conf)" >&2
    return 1
  fi
  THEME_SET="$2" THEME_KEYS="$THEME_COLOUR_KEYS" awk '
    { sub(/\r+$/, "") }
    /^[a-z]/ && (at = index($0, "=")) {
      key = substr($0, 1, at - 1)
      if (!(key in value)) value[key] = substr($0, at + 1)
    }
    END {
      count = split(ENVIRON["THEME_KEYS"], keys)
      for (i = 1; i <= count; i++) {
        v = value[keys[i]]
        if (length(v) != 7 || v !~ /^#[0-9a-fA-F]+$/) {
          printf "colour set \047%s\047: \047%s\047 must be a #rrggbb colour\n", \
            ENVIRON["THEME_SET"], keys[i] | "cat >&2"
          exit 1
        }
        out = out keys[i] "=" v "\n"
      }
      printf "%s", out
    }
  ' "$1/themes/colours/$2.conf"
}

# theme_render <varsfile> <template> <out> — fill in the placeholders. An unknown
# one is named on stderr; then <out> is left as it was and 1 is returned.
theme_render() {
  local vars="$1" template="$2" out="$3" tmp
  [ -f "$vars" ] && [ -f "$template" ] || { echo "missing template: $template" >&2; return 1; }
  tmp="$(mktemp "${TMPDIR:-/tmp}/theme.XXXXXX")" || return 1
  # LC_ALL=C: a locale with a decimal comma would break the iTerm2 JSON
  if LC_ALL=C THEME_TEMPLATE="$template" awk '
      function byte(h,    d) {
        d = "0123456789abcdef"; h = tolower(h)
        return (index(d, substr(h, 1, 1)) - 1) * 16 + index(d, substr(h, 2, 1)) - 1
      }
      NR == FNR {
        if (at = index($0, "=")) value[substr($0, 1, at - 1)] = substr($0, at + 1)
        next
      }
      {
        sub(/\r+$/, ""); rest = $0; line = ""
        while (match(rest, /@[a-z][a-z0-9_]*(:hex|:iterm)?@/)) {
          name = substr(rest, RSTART + 1, RLENGTH - 2); form = ""
          if (at = index(name, ":")) { form = substr(name, at + 1); name = substr(name, 1, at - 1) }
          if (!(name in value)) {
            printf "%s: unknown placeholder @%s@\n", ENVIRON["THEME_TEMPLATE"], name | "cat >&2"
            exit 1
          }
          v = value[name]
          if (form == "hex") sub(/^#/, "", v)
          if (form == "iterm")
            v = sprintf("\"Red Component\": %.6f, \"Green Component\": %.6f, \"Blue Component\": %.6f", \
              byte(substr(v, 2, 2)) / 255, byte(substr(v, 4, 2)) / 255, byte(substr(v, 6, 2)) / 255)
          line = line substr(rest, 1, RSTART - 1) v
          rest = substr(rest, RSTART + RLENGTH)
        }
        print line rest
      }
    ' "$vars" "$template" > "$tmp" && cat "$tmp" > "$out"; then
    rm -f "$tmp"
  else
    rm -f "$tmp"
    return 1
  fi
}

# theme_style_exists <root> <name>
theme_style_exists() {
  _theme_name_ok "$2" && [ -f "$1/themes/styles/$2/style.conf" ]
}

# theme_style_list <root>
theme_style_list() {
  local dir name
  for dir in "$1"/themes/styles/*/; do
    name="${dir%/}"; name="${name##*/}"
    theme_style_exists "$1" "$name" || continue
    printf '%s %s\n' "$name" "${dir}style.conf"
  done | _theme_ordered
}

# theme_style_get <root> <style> <key>
theme_style_get() { theme_get "$1/themes/styles/$2/style.conf" "$3"; }

# theme_vars <root> <colour> <style> <out> — everything a template may use
theme_vars() {
  local colours key
  if ! theme_style_exists "$1" "$3"; then
    echo "style '$3': not found (no themes/styles/$3/style.conf)" >&2
    return 1
  fi
  colours="$(theme_colour_vars "$1" "$2")" || return 1
  {
    printf '%s\ncolour=%s\nstyle=%s\n' "$colours" "$2" "$3"
    for key in title description engine history_header nvim_icons nvim_separators; do
      printf 'style_%s=%s\n' "$key" "$(theme_style_get "$1" "$3" "$key")"
    done
  } > "$4"
}

# theme_assemble_zshrc <root> <colour> <style> <out> — on error, explains on
# stderr, returns 1 and leaves <out> as it was
theme_assemble_zshrc() {
  local root="$1" colour="$2" style="$3" out="$4" engine engine_file theme template tmp vars
  vars="$(mktemp "${TMPDIR:-/tmp}/theme-vars.XXXXXX")" || return 1
  if ! theme_vars "$root" "$colour" "$style" "$vars"; then rm -f "$vars"; return 1; fi
  engine="$(theme_style_get "$root" "$style" engine)"
  engine_file="$root/shell/engines/$engine.zsh"
  theme="$root/themes/apps/theme.zsh"
  template="$root/shell/zshrc.in"
  case "$engine" in ''|*/*|.*) engine_file="" ;; esac
  if [ -z "$engine_file" ] || [ ! -f "$engine_file" ]; then
    echo "style '$style': unknown engine '$engine'" >&2
    rm -f "$vars"; return 1
  fi
  if [ ! -f "$theme" ] || [ ! -f "$template" ]; then
    echo "themes/apps/theme.zsh or shell/zshrc.in is missing" >&2
    rm -f "$vars"; return 1
  fi
  tmp="$(mktemp "${TMPDIR:-/tmp}/zshrc.XXXXXX")" || return 1
  if THEME_NAME="$colour $style" awk '
      function die(msg) {
        printf "theme \047%s\047: %s\n", theme, msg | "cat >&2"
        failed = 1; exit 1
      }
      BEGIN {
        theme = ENVIRON["THEME_NAME"]
        allowed["engine", "engine-top"] = allowed["engine", "prompt"] = 1
        allowed["engine", "engine-bottom"] = 1
        allowed["theme", "bat"] = allowed["theme", "fzf-colors"] = 1
        allowed["theme", "autosuggest"] = allowed["theme", "highlight"] = 1
        allowed["theme", "fzf-history"] = 1
        optional["engine-top"] = optional["engine-bottom"] = 1
      }
      { sub(/\r+$/, "") }

      role != "template" && /^# >>> slot / {
        marker = $0; sub(/^# >>> slot /, "", marker); sub(/[ \t]+$/, "", marker)
        if (open != "") die("slot \047" open "\047 has no end marker")
        if (!((role, marker) in allowed)) die("unknown slot \047" marker "\047 in the " role " file")
        if (marker in body) die("slot \047" marker "\047 is defined twice")
        open = marker; openrole = role; body[open] = ""
        next
      }
      role != "template" && /^# <<< slot / {
        marker = $0; sub(/^# <<< slot /, "", marker); sub(/[ \t]+$/, "", marker)
        if (marker != open) die("end marker of slot \047" marker "\047 does not match a start")
        open = ""
        next
      }
      role != "template" {
        if (open != "" && openrole != role) die("slot \047" open "\047 has no end marker")
        if (open != "") body[open] = body[open] $0 "\n"
        else if ($0 !~ /^[ \t]*(#.*)?$/) die("line outside a slot in the " role " file: " $0)
        next
      }

      # template
      open != "" { die("slot \047" open "\047 has no end marker") }
      /^#@slot / {
        marker = $0; sub(/^#@slot /, "", marker); sub(/[ \t]+$/, "", marker)
        if (marker in body) {
          printf "%s", body[marker]; used[marker] = 1
        } else if (!(marker in optional)) die("missing slot \047" marker "\047")
        next
      }
      { print }

      END {
        if (failed) exit 1
        for (marker in body)
          if (!(marker in used)) die("slot \047" marker "\047 is not used by shell/zshrc.in")
      }
    ' role=engine "$engine_file" role=theme "$theme" role=template "$template" > "$tmp" \
    && theme_render "$vars" "$tmp" "$out"; then
    rm -f "$tmp" "$vars"
  else
    rm -f "$tmp" "$vars"
    return 1
  fi
}

# theme_files <root> <colour> <style> <gendir> — build every file in <gendir>,
# then print one "kind|source|path relative to HOME|label" line for each
theme_files() {
  local root="$1" colour="$2" style="$3" gen="$4" dir engine list="" entry kind template name rel label
  theme_assemble_zshrc "$root" "$colour" "$style" "$gen/zshrc" || return 1
  theme_vars "$root" "$colour" "$style" "$gen/vars" || return 1
  dir="$root/themes/styles/$style"
  engine="$(theme_style_get "$root" "$style" engine)"
  list="zshrc|$gen/zshrc|.zshrc|zshrc"$'\n'
  for entry in \
    "theme|$dir/prompt.omp.json|oh-my-posh/dotfiles.omp.json|prompt theme" \
    "tmux|$dir/tmux.conf|.tmux.theme.conf|tmux theme" \
    "nvim|$root/themes/apps/theme.lua|.config/dotfiles/theme.lua|Neovim theme" \
    "iterm|$root/themes/apps/iterm.json|Library/Application Support/iTerm2/DynamicProfiles/dotfiles.json|iTerm2 profile" \
    "kitty|$root/themes/apps/kitty.conf|.config/kitty/kitty.conf|kitty config" \
    "ghostty|$root/themes/apps/ghostty.conf|.config/ghostty/config|ghostty config"
  do
    IFS='|' read -r kind template rel label <<< "$entry"
    [ "$kind" = theme ] && [ "$engine" != oh-my-posh ] && continue
    name="${template##*/}"
    theme_render "$gen/vars" "$template" "$gen/$name" || return 1
    list="$list$kind|$gen/$name|$rel|$label"$'\n'
  done
  printf '%s' "$list"
}

# profile_wants <kind> — should this machine get that kind of file?
profile_wants() {
  case "$1" in
    # The support folder only appears after iTerm2's first launch, so the app
    # itself also counts
    iterm)
      [ -d "${DOTFILES_ITERM_APP:-/Applications/iTerm.app}" ] ||
        [ -d "$HOME/Library/Application Support/iTerm2" ] ;;
    ghostty) [ -d "/Applications/Ghostty.app" ] || command -v ghostty >/dev/null 2>&1 ;;
    kitty)   [ -d "/Applications/kitty.app" ] || command -v kitty >/dev/null 2>&1 ;;
    *) return 0 ;;
  esac
}

# theme_pair <name> — the colours and style that replace an old profile
theme_pair() {
  case "$1" in
    velvet|catppuccin|streetpunk) echo "$1 slabs" ;;
    minimal) echo "velvet simple" ;;
    *) return 1 ;;
  esac
}

# theme_resolve <root> <colour or old profile name> [style] — "colour style"
theme_resolve() {
  local pair
  if [ -n "${3:-}" ]; then
    if theme_colour_exists "$1" "$2" && theme_style_exists "$1" "$3"; then
      echo "$2 $3"; return 0
    fi
  elif pair="$(theme_pair "$2")"; then
    echo "$pair"; return 0
  fi
  {
    echo "Unknown theme: $2 ${3:-}"
    echo "  Use: <colours> <style>"
    echo "  Colours: $(theme_colour_list "$1" | tr '\n' ' ')"
    echo "  Styles:  $(theme_style_list "$1" | tr '\n' ' ')"
  } >&2
  return 1
}

# theme_current <statefile> — "colour style" of the install it records. A state
# from before colour sets (profile=name) gives that profile's pair. Prints
# nothing without a record. The names are not checked against the repo.
theme_current() {
  local value
  value="$(theme_get "$1" theme)"
  if [ -n "$value" ]; then echo "$value"; return 0; fi
  value="$(theme_get "$1" profile)"
  if [ -n "$value" ]; then theme_pair "$value" || echo "$value"; fi
}

# theme_retire_old_iterm — iTerm2 profiles of the old layout, once the new one is
# in place. Needs backup_path (backup.sh); prints each "old|backup".
theme_retire_old_iterm() {
  local dir="$HOME/Library/Application Support/iTerm2/DynamicProfiles" name kept
  [ -f "$dir/dotfiles.json" ] || return 0
  for name in velvet catppuccin streetpunk; do
    [ -e "$dir/$name.json" ] || [ -L "$dir/$name.json" ] || continue
    kept="$(backup_path "$dir/$name.json" "$1")"
    mv "$dir/$name.json" "$kept"
    echo "$dir/$name.json|$kept"
  done
}
