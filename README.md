# dotfiles

**One colour file themes your whole terminal. A music player lives in your tmux.** macOS.

Pick a theme and the shell, prompt, tmux, Neovim and terminal all change together. Four colour
sets and three styles, every pair works: 12 looks from a few hundred lines of templates, not
twelve copies of every config.

```bash
git clone https://github.com/V01DL1NG/dotfiles.git ~/code/dotfiles
bash ~/code/dotfiles/bootstrap.sh      # new Mac: Homebrew, tools, your theme, the lot
```

Already set up? `./dot.sh` is one menu for everything, `./choose-profile.sh` switches theme,
`./update.sh` pulls and re-applies, `./doctor.sh` tells you what is wrong and how to fix it.

## The three things worth knowing

**Themes from one source.** A theme is a colour set (`themes/colours/*.conf`: catppuccin,
green, streetpunk, velvet) plus a style (`slabs`, `matrix`, `simple`). Templates in
`themes/apps/` hold placeholders such as `@accent@`, and the builder fills them in for Ghostty,
kitty, iTerm2, Neovim, zsh and tmux. Add a colour file and every app gets it.
[How to add one](docs/HANDBOOK.md#adding-a-colour-set).

**`mmm`, the player.** Spotify, Apple Music and what your browser plays, on one keyboard-driven
screen, in a tmux popup (`prefix P`) and as one line in the status bar. It has its own
repository: [MMM_CLI](https://github.com/V01DL1NG/MMM_CLI). Install it with `./update.sh add player`.

**`doctor`.** `./doctor.sh` checks the Mac against what the repo expects (tools, links, fonts,
tmux, Brewfile drift) and lists the fix for each problem. It changes nothing.
`./doctor.sh --only tmux` checks one part.

## Also in the box

Tmux, Neovim with LSP, Git with delta, SSH config, fzf and friends, Karabiner, Rectangle,
Touch ID for sudo, Dock layouts and macOS defaults. Each is a separate script you can run on
its own, and each backs up what it replaces. Machine roles, shareable profile files and
Brewfile presets are there too.

## Read on

- [Handbook](docs/HANDBOOK.md): how to use it day to day.
- [Reference](docs/REFERENCE.md): every script and what it touches, Linux quick start, Brewfile,
  tests, and how the repository keeps itself safe to publish.
- [Bootstrap](docs/bootstrap.md) and [moving from an old Mac](docs/migration.md).

## Tests

`./test.sh` runs health checks of this Mac and the test suites. They use scratch folders and
stand-ins, never your real config.
