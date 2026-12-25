# Prompt code of the oh-my-posh engine, as slots for shell/zshrc.in

# >>> slot prompt
# ===========================================================================
# PROMPT
# ===========================================================================

# The installer copies the theme here
OMP_THEME="$HOME/oh-my-posh/dotfiles.omp.json"
if [ ! -f "$OMP_THEME" ]; then
  echo "warn: Oh My Posh theme missing at $OMP_THEME — reapply with ./choose-profile.sh @colour@ @style@" >&2
fi

eval "$(oh-my-posh init zsh --config "$OMP_THEME")"
# <<< slot prompt
