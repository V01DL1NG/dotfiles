# Keyboard-first shell — editor defaults, vi-mode extras, fuzzy pickers
# Docs: docs/HANDBOOK.md → "Keyboard-First Workflow"

# ── Editor ────────────────────────────────────────────────────────────────────
if command -v nvim >/dev/null 2>&1; then
  export EDITOR=nvim VISUAL=nvim
  alias vi='nvim'
  alias vim='nvim'
fi

# ── Vi-mode extras ────────────────────────────────────────────────────────────
# v (normal mode): edit the current command line in $EDITOR
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey -M vicmd 'v' edit-command-line

# text objects: ci" da( yi[ …
autoload -Uz select-quoted select-bracketed
zle -N select-quoted
zle -N select-bracketed
for _keys_c in {a,i}{\',\",\`}; do
  bindkey -M viopp "$_keys_c" select-quoted
done
for _keys_c in {a,i}${(s..)^:-'()[]{}<>bB'}; do
  bindkey -M viopp "$_keys_c" select-bracketed
done
unset _keys_c

# insert mode: Ctrl-A / Ctrl-E jump to start / end of line
bindkey -M viins '^A' beginning-of-line
bindkey -M viins '^E' end-of-line

# ── Pickers ───────────────────────────────────────────────────────────────────
# _keys_need <tool>… — succeeds only if every tool is installed
_keys_need() {
  local t
  for t in "$@"; do
    if ! command -v "$t" >/dev/null 2>&1; then
      echo "keys: $t not found" >&2
      return 1
    fi
  done
}

# _keys_container <prompt> [docker ps flags…] — pick one container, print its name
_keys_container() {
  local prompt="$1"; shift
  docker ps "$@" --format '{{.Names}}\t{{.Image}}\t{{.Status}}' \
    | fzf --no-multi --prompt="$prompt" --tabstop=24 \
    | cut -f1
}

# dex [cmd…] — pick a running container and exec into it (bash, else sh)
dex() {
  _keys_need docker fzf || return 1
  local c
  c="$(_keys_container 'exec> ')"
  [[ -n "$c" ]] || return 0
  if (( $# )); then
    docker exec -it "$c" "$@"
  else
    docker exec -it "$c" sh -c 'command -v bash >/dev/null 2>&1 && exec bash || exec sh'
  fi
}

# dlog — pick any container (running or stopped) and follow its logs
dlog() {
  _keys_need docker fzf || return 1
  local c
  c="$(_keys_container 'logs> ' -a)"
  [[ -n "$c" ]] || return 0
  docker logs -f --tail 200 "$c"
}

# bi [query] — fuzzy-find formulae and casks, install the selection (Tab = multi)
bi() {
  _keys_need brew fzf || return 1
  local sel
  sel="$({ brew formulae; brew casks; } \
    | fzf --multi --query="$*" --prompt='brew install> ' --preview 'brew info {}')"
  [[ -n "$sel" ]] || return 0
  brew install ${(f)sel}
}

# bu [query] — fuzzy-find installed leaves and casks, uninstall the selection
bu() {
  _keys_need brew fzf || return 1
  local sel
  sel="$({ brew leaves; brew list --cask; } \
    | fzf --multi --query="$*" --prompt='brew uninstall> ' --preview 'brew info {}')"
  [[ -n "$sel" ]] || return 0
  brew uninstall ${(f)sel}
}

# fkill [-SIGNAL] — pick processes and signal them (default TERM; fkill -9 to force)
fkill() {
  _keys_need fzf || return 1
  local sig="${1:--TERM}" pids
  pids="$(ps -eo pid,user,comm | sed 1d \
    | fzf --multi --prompt="kill ${sig}> " | awk '{print $1}')"
  [[ -n "$pids" ]] || return 0
  kill "$sig" ${(f)pids}
}

# ── Shortcuts ─────────────────────────────────────────────────────────────────
alias dc='docker compose'
alias reload='exec zsh'

# t [dir] — tmux sessionizer (same picker as prefix f inside tmux)
t() {
  local s="$HOME/.tmux/tmux-sessionizer.sh"
  if [[ ! -x "$s" ]]; then
    echo "keys: $s not found — run ./setup/tmux-config.sh" >&2
    return 1
  fi
  "$s" "$@"
}
