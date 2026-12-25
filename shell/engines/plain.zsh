# Prompt code of the plain zsh engine, as slots for shell/zshrc.in

# >>> slot prompt
# ===========================================================================
# PROMPT — plain zsh (no prompt engine required)
# ===========================================================================

# Git branch for prompt — silent if not in a repo
_git_branch() {
  local branch
  branch=$(git symbolic-ref --short HEAD 2>/dev/null) || return 0
  branch=${branch//\%/%%}   # a % in a branch name is not a prompt escape
  printf ' %%F{@accent@}[%s]%%f' "$branch"
}
setopt PROMPT_SUBST
PROMPT='%F{@accent2@}%n@%m%f %F{@accent@}%~%f$(_git_branch) %F{@accent2@}❯%f '
# <<< slot prompt
