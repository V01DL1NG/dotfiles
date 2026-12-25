# Colours of the @colour@ colour set. scripts/lib/themes.sh puts each slot into
# shell/zshrc.in; every slot below is required.

# >>> slot bat
export BAT_THEME="ansi"
# <<< slot bat

# >>> slot fzf-colors
    --color=bg+:@slab@,bg:@bg@,spinner:@accent@,hl:@accent2@
    --color=fg:@text@,header:@accent@,info:@muted@,pointer:@accent@
    --color=marker:@accent@,fg+:@text@,prompt:@accent@,hl+:@accent2@,border:@deco@
# <<< slot fzf-colors

# >>> slot fzf-history
  # ctrl-r: history search. atuin takes this key over where it is installed.
  export FZF_CTRL_R_OPTS="--layout=reverse --header='@style_history_header@'"
# <<< slot fzf-history

# >>> slot autosuggest
  ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=@muted@"
# <<< slot autosuggest

# >>> slot highlight
  ZSH_HIGHLIGHT_STYLES[command]="fg=@accent2@,bold"
  ZSH_HIGHLIGHT_STYLES[builtin]="fg=@accent2@,bold"
  ZSH_HIGHLIGHT_STYLES[alias]="fg=@accent2@,bold"
  ZSH_HIGHLIGHT_STYLES[function]="fg=@accent2@,bold"
  ZSH_HIGHLIGHT_STYLES[unknown-token]="fg=@error@,underline"
  ZSH_HIGHLIGHT_STYLES[path]="fg=@text@,underline"
  ZSH_HIGHLIGHT_STYLES[single-quoted-argument]="fg=@string@"
  ZSH_HIGHLIGHT_STYLES[double-quoted-argument]="fg=@string@"
  ZSH_HIGHLIGHT_STYLES[dollar-quoted-argument]="fg=@string@"
  ZSH_HIGHLIGHT_STYLES[commandseparator]="fg=@accent@"
  ZSH_HIGHLIGHT_STYLES[redirection]="fg=@accent@"
  ZSH_HIGHLIGHT_STYLES[globbing]="fg=@number@"
  ZSH_HIGHLIGHT_STYLES[comment]="fg=@muted@"
# <<< slot highlight
