# shellcheck shell=bash
# scripts/lib/zshrc-roles.sh — keep role blocks across a ~/.zshrc replacement.
# Source this; do not run.

# extract_role_blocks <file> — print each complete role block verbatim, each
# preceded by one blank line. Returns 2, with a warning, if a block has no end.
extract_role_blocks() {
  [ -f "$1" ] || return 0
  awk '
    function unterminated() {
      printf "warning: role:%s has no end marker in ~/.zshrc — not carried over; copy it from the backup\n", name | "cat >&2"
      bad = 1; inside = 0
    }
    /^# <<< role:.* >>>$/ {
      if (inside) unterminated()
      name = $0; sub(/^# <<< role:/, "", name); sub(/ >>>$/, "", name)
      block = $0 "\n"; inside = 1; next
    }
    inside {
      block = block $0 "\n"
      if ($0 == "# <<< /role:" name " >>>") { printf "\n%s", block; inside = 0 }
    }
    END { if (inside) unterminated(); exit bad ? 2 : 0 }
  ' "$1"
}
