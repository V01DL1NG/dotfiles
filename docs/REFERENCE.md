# Reference

Everything the setup does, script by script. The short version is the [README](../README.md); the day-to-day guide is the [handbook](HANDBOOK.md).

Dotfiles and setup scripts for macOS terminal environment. Setup scripts install dependencies via Homebrew and back up any existing config. The shell, prompt, tmux, Neovim and terminal theme files are built from a colour set and a style in `themes/`. All of them are copied, so your copies are free to edit. The tmux, Neovim, Git and SSH configs are symlinked, so editing those edits the file in the repo.

## Quick Start

**New Mac.** Clone the repository, then run the bootstrap:

```bash
git clone https://github.com/V01DL1NG/dotfiles.git ~/code/dotfiles
bash ~/code/dotfiles/bootstrap.sh
```

`bootstrap.sh` checks macOS and the Command Line Tools, installs Homebrew, asks before
installing a newer bash (macOS ships 3.2 and parts of the setup need 4), applies the minimal
macOS settings and runs `install-all.sh`, which also offers the media player and Spotify. It can also run in one line: `curl -fsSL https://raw.githubusercontent.com/V01DL1NG/dotfiles/main/bootstrap.sh | bash`.
The step-by-step runbook is [docs/bootstrap.md](bootstrap.md); what to carry over from an
old Mac is in [docs/migration.md](migration.md).

**Already have the repo:** `./dot.sh` is one menu for everything below. It shows what is set up
and runs the matching script (`fzf`, or a numbered list without it).
```bash
./dot.sh                       # the menu; ./dot.sh --list only prints it

# Install tools, your theme, git, tmux, nvim, ssh.
# Asks which theme, unless one is already installed, and on macOS whether to add the
# media player and set up Spotify.
./install-all.sh               # or: ./install-all.sh catppuccin slabs

# Switch to another theme later (applied roles are kept)
./choose-profile.sh

# Pull latest changes, re-apply your theme non-destructively and update added tools
./update.sh

# Check your setup health at any time
./doctor.sh
```

Or run individual setup scripts:

```bash
./choose-profile.sh       # shell, prompt, tmux, Neovim and terminal theme
./setup/tools-config.sh   # fzf, bat, lazygit, btop, zsh plugins + smart tools
./setup/git-config.sh     # gitconfig + delta
./setup/tmux-config.sh    # tmux + now-playing
./setup/nvim-config.sh    # neovim + LSP servers
./setup/rectangle-config.sh  # window shortcuts (macOS)
./setup/karabiner-config.sh  # Karabiner-Elements config, ISO keyboard (macOS)
./setup/spotify-config.sh    # spotify_player and sign-in (Premium), for mmm and "sp find"
./update.sh add player       # the media player, mmm
./setup/ssh-config.sh     # SSH config
./setup/fastfetch-config.sh  # ff: fastfetch with art that fits the terminal
./setup/font-config.sh       # Nerd Font check and terminal font setup
./setup/macos-defaults.sh    # macOS settings: minimal or opinionated preset
./setup/dock-config.sh       # Dock layout for work or personal (macOS, without sudo)
./setup/touchid-sudo.sh      # Touch ID for sudo, also in tmux
./setup/statusline-customize.sh  # Claude Code status line
```

## How it fits together

| Part | Lives in | Reaches your Mac by |
|---|---|---|
| Shell, prompt, tmux theme, Neovim theme, terminal colours | `themes/`, `shell/` | built and **copied** by `choose-profile.sh` / `update.sh` |
| tmux, Neovim, Git, SSH configs, Karabiner | `config/` | **symlinked**: editing them edits the repo (`gitconfig` and `ssh_config` are untracked copies) |
| Machine roles | `roles/` | marked blocks in `~/.zshrc`, added by `role.sh` |
| Your own profiles: Dock layouts, Brewfile presets | `dock/`, `Brewfile.d/` | written by the configurators, ignored by git |
| Media player `mmm` | its own repository, MMM_CLI | installed and updated by `update.sh` |
| Machine-only settings | `~/.zshrc_local`, `~/.config/mmm/local.toml` | never touched |

## Linux Quick Start

**Headless Linux server — one command:**
```bash
curl -fsSL https://raw.githubusercontent.com/V01DL1NG/dotfiles/main/bootstrap-server.sh | bash
```

**Linux desktop — already have the repo:**
```bash
./install-all.sh velvet simple   # tools, a plain theme (recommended first), git, tmux, nvim
./doctor.sh                  # verify setup health; --quiet and --only <section> narrow it
```

Supported package managers: apt (Ubuntu/Debian), dnf (Fedora), pacman (Arch), Homebrew on Linux.

> Note: Some tools (lazygit, delta, atuin) are not available in all package managers. The installer skips them with a warning when unavailable.

## Themes

A theme is two choices: a **colour set** and a **style**. Every combination works.

```bash
./choose-profile.sh                      # picker: colours, then style, with a preview
./choose-profile.sh streetpunk matrix    # install directly
```

The picker uses `fzf`, or a numbered list without it. The current theme is listed first.
Leaving the picker changes nothing.

| Colour set | Look |
|------------|------|
| **velvet** | deep purple, lavender and sakura |
| **catppuccin** | Catppuccin Mocha: mauve, blue and green |
| **streetpunk** | cyberpunk red and cyan |
| **green** | classic Matrix green |

| Style | Look | Needs |
|-------|------|-------|
| **simple** | plain zsh prompt, no decoration | nothing; good for servers |
| **slabs** | slanted blocks and strong accents | Oh My Posh, Nerd Font |
| **matrix** | frames, brackets, hex exit codes | Oh My Posh, Nerd Font |

A theme covers zsh (fzf, suggestions, highlighting), the prompt, tmux, Neovim, kitty,
Ghostty and iTerm2. `bat` follows the terminal's colours. `delta`, `lazygit`, `btop` and
`yazi` do not follow the theme yet. Installed files are local copies, so you can edit them.
To make your own, see [Adding a colour set](HANDBOOK.md#adding-a-colour-set).

After installing:

- **iTerm2:** once only, in Settings > Profiles, set **Dotfiles** (or **Dotfiles Glass**)
  as the default. Later switches update it by itself.
- **kitty:** press `Ctrl+Shift+F5` (`⌃⌘,` on macOS), or restart it.
- **Neovim:** restart windows that are already open.
- **Old tmux overrides:** if `~/.tmux.conf.local` sets status bar colours, run
  `./setup/tmux-config.sh` again; the installer says when this applies.
- **History search:** where `atuin` is installed it handles `Ctrl-R`, so fzf's history
  header does not show. atuin is not themed.

**Coming from the old profiles:** `./update.sh` moves your install. `velvet`,
`catppuccin` and `streetpunk` become those colours with `slabs`; `minimal` becomes
`velvet simple`. The old names still work with `./choose-profile.sh`. Powerlevel10k is
no longer used; your `~/.p10k.zsh` is left where it is.

### Machine roles

Roles are additive snippets that layer on top of any theme. Stack as many as you like:

```bash
./role.sh apply work      # add corp proxy stubs + git identity reminder
./role.sh apply personal  # add project shortcuts, daily note helper
./role.sh apply server    # add GUI tool fallbacks, larger history, ASCII prompt option
./role.sh apply keys      # add keyboard-first shell: nvim as editor, docker/brew/kill pickers
./role.sh apply dev       # add proj-new and proj-clone project helpers
./role.sh apply secrets   # add secret(): read secrets from 1Password CLI or GPG files
./role.sh apply ai        # add AI launcher aliases (needs ~/code/ai-launcher)
./role.sh list            # show every role
./role.sh status          # see which roles are active
./role.sh remove work     # cleanly remove a role from ~/.zshrc
```

`role.sh apply work` and `personal` also apply that Dock layout, if you have saved one.

Each role appends a clearly-marked block to `~/.zshrc` that can be removed without touching anything else.

### Profile containers

A profile container is a single self-installing `.profile.sh` file with all config files base64-embedded. Share one file and someone can rebuild your setup, with or without the repo.

```bash
# Pack a theme into a shareable container
./scripts/profile.sh pack velvet slabs -o velvet.profile.sh
./scripts/profile.sh pack catppuccin simple --name "Team Setup" -o team.profile.sh

# Export your own live config (after personal edits)
./scripts/profile.sh export --name "My Setup" --desc "Personal tweaks" -o mine.profile.sh

# Look inside, compare with your files, then install. None of these run the file.
./scripts/profile.sh info team.profile.sh
./scripts/profile.sh diff team.profile.sh
./scripts/profile.sh import team.profile.sh
```

**A container is also a program.** `bash team.profile.sh` installs it without the repo,
but runs whatever is in the file, and so does `bash team.profile.sh --info`. Use that only
for files you made or from someone you trust. With a file from anyone else, use the
`profile.sh` commands above: they read it without running it, and refuse it if it would
write anywhere but `~/.zshrc`, `~/.p10k.zsh`, `~/oh-my-posh/`, iTerm2's
`DynamicProfiles/`, the Ghostty and Kitty config files, `~/.tmux.theme.conf` or
`~/.config/dotfiles/theme.lua`. What it installs can still run commands (a `.zshrc` when
you open a shell, and terminal, prompt and Neovim files can too), so check it with `diff`
first.

What `export` captures: `~/.zshrc`, the `.omp.json` prompt theme (or `~/.p10k.zsh` on an
old setup), the tmux and Neovim theme files, and all iTerm2 DynamicProfiles.

Installing a container installs a missing prompt engine and backs up any existing configs with a timestamp before overwriting.

## Brewfile

`Brewfile` is the curated list of formulae, apps and VS Code extensions for a new Mac.
The setup scripts do not install it, so run it yourself from the repo folder:

```bash
brew bundle install --file=Brewfile
```

Smaller presets live in `Brewfile.d/`:

| Preset | For |
|--------|-----|
| `core` | what the themes and shared configs need |
| `dev` | `core` plus general development tools and apps |
| `security` | optional: Ghidra, nmap, Wireshark and similar, for systems you own or may test; kept out of the root `Brewfile` |

```bash
brew bundle install --file=Brewfile.d/core
```

### Building and editing presets

```bash
./scripts/brewfile-maker.sh dev                  # edit a preset
./scripts/brewfile-maker.sh mine --from core     # new preset, starting from another one
./scripts/brewfile-maker.sh mine                 # new preset with nothing selected
./scripts/brewfile-maker.sh --list               # list presets
./scripts/brewfile-maker.sh --show core          # print one
./scripts/brewfile-maker.sh --diff core dev      # compare two
./scripts/brewfile-maker.sh --install core       # brew bundle a preset
```

The picker needs `fzf`. It lists the root `Brewfile`, plus the entries of the preset you
start from. Those come first, marked `*>` and already selected. `Tab` toggles an entry,
`Enter` saves, `Esc` cancels. In a new, empty preset, press `Tab` on each package you want
before `Enter`.

Saving rewrites the preset and groups it by type. Entry options are kept, but hand-written
comments are not, so check `git diff` before committing.

### Checking for drift

```bash
./scripts/brew-audit.sh                          # what differs between this Mac and the Brewfile
./scripts/brew-audit.sh --ignore steam cask:kodi # stop asking about personal apps
```

A package in any preset in `Brewfile.d/` counts as listed, a tap-qualified name matches its plain
name, and a formula macOS provides itself (such as `jq`) counts as installed. The ignore list is
`~/.config/dotfiles/brew-ignore`, outside the repository, so personal apps stay out of git.
`./doctor.sh` uses the same comparison. Add what you want to keep by hand. `./scripts/brew-audit.sh --fix` appends every untracked
formula and app it finds, including ones you removed on purpose, so review the diff.
Do not regenerate the file with `brew bundle dump`: that overwrites the curated list.

## What's Included

### Zsh (`shell/` + `themes/` / `choose-profile.sh`)

`~/.zshrc` is one self-contained file, built when you install or update a theme: the shared code in `shell/zshrc.in`, the prompt code of the style's engine from `shell/engines/`, and the colours from `themes/apps/theme.zsh`. A change in the repo reaches your shell after `./update.sh` or `./choose-profile.sh <colours> <style>`.

Every theme adds Homebrew to `PATH` when the shell does not have it yet.

Put machine-specific lines (extra `PATH` entries, personal aliases) in `~/.zshrc_local`. Every theme loads it last, and it is never overwritten. Installing or updating a theme keeps applied roles. To turn off the background Atuin sync, set `ATUIN_SYNC=0` in `~/.zshenv`; setting it in `~/.zshrc_local` is too late. Role blocks are added after it, so they run after `~/.zshrc_local`.


| Feature | Details |
|---------|---------|
| Vi mode | `Esc` for normal mode, cursor changes shape |
| History | 50k lines, deduplicated, shared across sessions |
| History search | `Up/Down` matches anywhere in command; `Ctrl-R` opens atuin TUI |
| Completion | Arrow-key menu, case-insensitive, cached dump (fast starts) |
| Navigation | `autocd`, `autopushd`, zoxide smart jump (`z <partial>`) |
| fzf | `Ctrl-T` file picker (fd-powered, bat preview), `Alt-C` dir picker |
| Autosuggestions | Ghost text from history as you type |
| Syntax highlighting | Commands coloured in the theme's colours |
| direnv | Auto-loads/unloads `.envrc` on `cd` |

**Aliases:**

| Alias | Command |
|-------|---------|
| `ls` / `ll` / `lt` | `eza` with icons, tree view |
| `cat` / `catp` | `bat` with syntax highlighting |
| `rawcat` | Original `cat` (no highlighting) |
| `lg` | `lazygit` |
| `top` | `btop` |
| `py` | `python3` |
| `cls` | `clear` |
| `whatsmyip` | Show public IP |

**Functions:**

| Function | Description |
|----------|-------------|
| `meminfo` | Memory usage via native macOS `vm_stat` |
| `jamflogs` | Tail last 100 lines of Jamf log |
| `copy` | Pipe stdout to clipboard (`pbcopy` on macOS, `xclip`/`xsel` on Linux desktop) |
| `y` | Open the yazi file manager; on quit, the shell moves to the folder you were in (needs `yazi`) |

**Also in the Brewfile**, with no shell setup: `rg` (ripgrep, fast search), `tldr` (short
command examples, package `tlrc`) and `fastfetch` (system summary).

### Neovim (`init.lua` / `nvim-config.sh`)

Plugin manager: **lazy.nvim** (auto-bootstraps on first launch)

| Category | Plugins |
|----------|---------|
| Theme | TokyoNight recoloured in your theme's colours |
| Layout | VS Code style: sidebar, file tabs (bufferline), a path line above the file |
| Status bar | Lualine: mode, branch, errors and warnings, position, indent, encoding, line ending, file type |
| File explorer | nvim-tree, opens by itself with a file or folder |
| Fuzzy finder | Telescope (`<Space>ff`, `<Space>fg`, `<Space>fb`) |
| Syntax | Treesitter (auto-install) |
| LSP | Mason auto-installs lua_ls, pyright, ts_ls, bashls (the last three need `node`), with nvim-cmp completion |
| Keybinding help | which-key popup on `<Space>` |
| Auto-pairs | Auto-close brackets, quotes, parentheses |
| Motion | Leap.nvim (`s{char}{char}`) |
| Git | Fugitive + Gitsigns (hunk staging, blame, diff in-buffer) |
| Editing | vim-commentary, vim-surround, vim-repeat |
| Visual | indent-blankline, vim-illuminate |

The sidebar opens when you start Neovim with a file or folder in a window at least 100
columns wide. It stays closed for Git commit and rebase messages, when comparing files and
for piped text. Quitting the last file also quits the sidebar. `:bdelete` and `:close`
close a file, not Neovim. Click a tab to switch to it, or its × to close it; a file with
unsaved changes stays open.

**Key mappings (leader = Space):**

| Key | Action |
|-----|--------|
| `<Space>w` | Save |
| `<Space>q` | Quit |
| `<Space>n` | Toggle file explorer |
| `<Space>e` | Focus file explorer |
| `⌥h/j/k/l` | Move across nvim splits and tmux panes |
| `<Space>ff` | Find files |
| `<Space>fg` | Live grep |
| `<Space>fb` | Switch buffer |
| `gd` | Go to definition (LSP) |
| `gr` | Find references (LSP) |
| `K` | Hover docs (LSP) |
| `<Space>rn` | Rename symbol (LSP) |
| `<Space>ca` | Code action (LSP) |
| `[d` / `]d` | Previous/next diagnostic |
| `]c` / `[c` | Next/previous git hunk |
| `<Space>hs` | Stage hunk |
| `<Space>hr` | Reset hunk |
| `<Space>hb` | Blame line |
| `<Space>hd` | Diff this file |

### Tmux (`tmux.conf` / `tmux-config.sh`)

Colours and status bar style come from the installed theme.

| Setting | Value |
|---------|-------|
| Prefix | `Ctrl+a` |
| Mouse | Enabled |
| Copy mode | Vi keys, `y` copies to clipboard |
| Scrollback | 10,000 lines |
| Status bar | now-playing and clock, in the theme's style |
| Pane borders | labelled, the active one highlighted |

**Keybindings:**

| Key | Action |
|-----|--------|
| `Ctrl+a \|` | Split vertical |
| `Ctrl+a -` | Split horizontal |
| `Ctrl+a h/j/k/l` | Navigate panes (vim-style) |
| `⌥h/j/k/l` | Navigate panes without the prefix (left Option) |
| `Ctrl+a H/J/K/L` | Resize pane (repeatable) |
| `Ctrl+a f` | Session picker (sessions + recent directories) |
| `Ctrl+a g` | lazygit popup |
| `Ctrl+a P` | media player (`mmm`); a click on the now-playing part does the same |
| `Ctrl+a :` | Command box (centred popup) |
| `Ctrl+a Ctrl+p` | Built-in command prompt |
| `Ctrl+a m` | Toggle mouse |
| `Ctrl+a [` | Enter copy mode |
| `Ctrl+a r` | Reload config |
| `Ctrl+a Ctrl+s` | Save session (resurrect) |
| `Ctrl+a Ctrl+r` | Restore session (resurrect) |

**Plugins:** tmux-resurrect (session persistence) + tmux-continuum (auto-save every 15min). TPM auto-bootstraps on first load.

### Git (`gitconfig.template` / `git-config.sh`)

`git-config.sh` copies `config/gitconfig.template` to `config/gitconfig` on first run and links `~/.gitconfig` to that copy. The copy is untracked, so your identity and local edits stay out of the repo. Later runs do not overwrite it, so template changes have to be merged by hand.


| Feature | Details |
|---------|---------|
| Diff pager | Delta with side-by-side, syntax highlighting, gruvbox theme |
| Pull strategy | Rebase (cleaner history) |
| Push | Auto-sets upstream remote |
| Fetch | Auto-prunes stale branches |
| Rerere | Remembers conflict resolutions |
| Diff algorithm | Histogram |
| Conflict style | zdiff3 |

**Aliases:**

| Alias | Command |
|-------|---------|
| `git lg` | Pretty log graph |
| `git st` | Short status |
| `git amend` | Amend last commit (keep message) |
| `git undo` | Undo last commit (keep changes) |
| `git branches` | Branches sorted by recent activity |
| `git last` | Show last commit with stats |

### Spotify from the shell (`scripts/sp.sh`)

Controls the Spotify app on macOS. The commands are `mmm sp` (MMM_CLI); `sp.sh` passes them
on and adds `find` and `dash`, so it needs mmm installed (`./update.sh add player`). It uses
AppleScript, so it needs no sign-in or tokens and does not start `spotify_player`. The first
time, macOS may ask you to let the terminal control Spotify.

```bash
./scripts/sp.sh                 # what is playing
./scripts/sp.sh toggle          # also: play, pause, next, prev
./scripts/sp.sh play <link>     # a Spotify share link or spotify: URI
./scripts/sp.sh seek +15        # or -15, 90, 1:30
./scripts/sp.sh vol -10         # or a level from 0 to 100
./scripts/sp.sh shuffle         # also: repeat; add on or off to set it
./scripts/sp.sh link            # share link for the current track
./scripts/sp.sh find [words]    # search, then play or copy a link
./scripts/sp.sh dash            # opens mmm
./scripts/sp.sh viz             # spotify_player with its audio visualizer
```

It never starts Spotify unless you run `sp.sh open`.

`viz` opens `spotify_player` with its visualizer turned on for that run. The bars show only
when it plays the audio itself: press `D` in it and choose the `spotify-player` device.

`find` opens a list in `fzf` (it also needs `jq`). It starts with your liked tracks, saved
albums, playlists, followed artists and saved shows, filtered as you type. These come from
`spotify_player`'s cache, so they are as new as its last run. It does not look inside
playlists. `ctrl-s` searches all of Spotify for what you typed (up to 10 of each kind), and
`ctrl-l` goes back. `Enter` plays the selection in the Spotify app; `ctrl-y` copies its link.
The search uses `spotify_player` and its sign-in (`./setup/spotify-config.sh`).

**Sign-in problem: "redirect_uri: Not matching configuration".** `spotify_player` 0.25.2 has
a bug ([#1114](https://github.com/aome510/spotify-player/issues/1114), fixed in git, not yet
in a release): its two sign-in steps want different redirect addresses, so no single
setting passes both. The workaround from that issue:

1. In `~/.config/spotify-player/app.toml` set
   `login_redirect_uri = "http://127.0.0.1:8989/ncspot_login"`.
2. Run `spotify_player authenticate`. The Web API step now works; ignore the error on the second.
3. Set `login_redirect_uri` back to `http://127.0.0.1:8989/login`.
4. Run `spotify_player` once and finish the sign-in it asks for.

Until the Web API step has worked, `sp find` shows the library only, and `ctrl-s` ends after
15 seconds with "no answer: the Spotify sign-in may have expired". `brew install --HEAD
spotify_player` builds the fixed version instead.

### Media player (`mmm`)

A terminal player for Spotify, Apple Music and what a browser plays. It has its own
repository, [MMM_CLI](https://github.com/V01DL1NG/MMM_CLI); this one only
fetches and configures it.

```
MMM_CLI  (code, releases as git tags)
   ▲ fetched by  ./update.sh [add player]
dotfiles ── config/player.toml  ──link──▶ ~/.config/mmm/config.toml
         ── scripts/lib/mmm.sh  ──────▶ ~/.local/bin/mmm, PATH block in ~/.zshenv
         ── config/tmux.conf    ──────▶ prefix P and a click on the bar open mmm
         ── scripts/now-playing.sh ───▶ the track in the tmux status bar (not part of mmm)
```

```bash
./update.sh add player                        # newest release
./update.sh                                   # keeps it at the newest release
./update.sh add player@v0.2.0                 # stay on one release
./update.sh add player --from ~/code/MMM_CLI  # run from a local copy; update leaves it alone
./setup/spotify-config.sh                     # sign in, for search, library and playlists
mmm doctor                                    # what is set, found and missing
```

- **Open it:** `Ctrl+a P`, a click on the now-playing part of the bar, `sp dash` or `mmm`.
- **Settings:** `config/player.toml`, only what differs from the defaults. This machine's
  exceptions go in `~/.config/mmm/local.toml`.
- **What this machine asked for:** `~/.config/mmm/install`.
- **Keys and requirements:** see MMM_CLI's README.
- **New release:** in MMM_CLI raise `__version__`, commit, tag `vX.Y.Z` and push; each
  machine gets it with its next `./update.sh`.

### Fastfetch (`ff` / `fastfetch-config.sh`)

`ff` runs fastfetch in the Street Punk colours with anime art beside the info. The art is
shrunk to fit the terminal each time, and is never enlarged. Under 70 columns or 15 rows
you get the info alone.

```bash
./setup/fastfetch-config.sh   # adds the ff alias to ~/.zshrc_local
ff                            # print once
ff --live                     # redraw when the terminal is resized (Ctrl-C quits)
ff --help                     # all of ff; ff help new, ff help live, ff rm -h
```

It needs `fastfetch` and `python3`; without `python3` there is no art. The info labels are
written for macOS. The colours are fixed in `config/fastfetch/streetpunk.jsonc` and do not
follow the installed theme. Run `ff` rather than that file directly: its logo path assumes
the repo is in `~/code/dotfiles`, which `ff` overrides.

Setup also makes plain `fastfetch` open `ff` in your interactive shell. With any arguments,
and in scripts, `fastfetch` is still the real program, which `ff` needs.

A profile is an art file plus a fastfetch config. Yours live in `~/.config/ff/profiles/`
(or under `$XDG_CONFIG_HOME`). The built-in `streetpunk` profile is read-only.

```bash
ff check art.txt              # validate art and show the terminal size it needs
ff new cat --art art.txt --accent '#00ff00' --accent2 '#c77dff'
ff list                       # * marks the active profile
ff show cat                   # preview without switching
ff use cat                    # switch
ff edit cat                   # edit the art (--config for the layout)
ff rm cat                     # asks first; the active profile is kept
```

Art can be Braille, which is shrunk to fit, or ASCII and other single-width text, which is
hidden when it does not fit. Tabs, ANSI codes and double-width characters are rejected.
Colour markers are not supported. The source and
license of the current art are not recorded, so check them before publishing a copy of the
repo.

### Tools (`tools-config.sh`)

Installs via Homebrew:

| Tool | Purpose |
|------|---------|
| **fzf** | Fuzzy finder (`Ctrl-T` files, `Alt-C` dirs) |
| **eza** | `ls` replacement with icons and tree view |
| **bash** | A current Bash (macOS ships 3.2; some scripts need 4 or later) |
| **fd** | Fast, gitignore-aware find — powers fzf file search |
| **bat** | Syntax-highlighted `cat` replacement |
| **lazygit** | Terminal UI for git |
| **btop** | System monitor |
| **zoxide** | Smart `cd` — learns your most-visited dirs (`z <partial>`) |
| **atuin** | Shell history database — `Ctrl-R` with timestamps, exit codes, directory context |
| **direnv** | Auto-loads `.envrc` per directory |
| **zsh-autosuggestions** | Ghost text from history |
| **zsh-syntax-highlighting** | Command colouring (theme colours) |
| **zsh-history-substring-search** | Up/Down matches anywhere in command, not just prefix |

### Keeping up to date (`update.sh`)

```bash
./update.sh          # pull latest + smart re-apply, then update added tools
./update.sh --check  # preview what would change (no writes)
./update.sh add player   # add the media player to this machine
```

It installs no software, apart from tools you added with `add`. The pull is skipped while the
repo has uncommitted changes.

**Updating from before the repo had folders:** run `./update.sh` once. It moves your local
`gitconfig`, `ssh_config` and `statusline-config.json` into `config/` and re-points the
links in your home folder. To preview the changes first, run `git pull --rebase`, then
`./update.sh --check` (before the pull, the old script cannot show them). After a pull
alone, tmux and Neovim do not load their config until you run `./update.sh`.

Uses three-way hash comparison:

| State | Action |
|-------|--------|
| File unchanged by you, repo updated | Auto-update silently |
| File edited by you, repo unchanged | Keep your version |
| Both you and repo changed it | Show diff, prompt Y/n |

This covers every file the installed theme has: `~/.zshrc`, the prompt, tmux and Neovim theme files, the iTerm2 profile and the Ghostty and Kitty configs. If a theme cannot be built, the update stops without changing any of them.

Your edits are never silently overwritten. Backups are saved next to the file, except for iTerm2 profiles: iTerm2 loads every file in `DynamicProfiles/`, so those go to `~/.dotfiles-backups/iterm2-dynamic-profiles/`.

### Terminals

The theme writes `~/.config/kitty/kitty.conf` and `~/.config/ghostty/config` when those
terminals are installed. For iTerm2 it writes one dynamic profile file with **Dotfiles**
(solid) and **Dotfiles Glass** (20% transparency and blur).

### Prompt

`simple` uses a plain zsh prompt. `slabs` and `matrix` use Oh My Posh with
`~/oh-my-posh/dotfiles.omp.json`. If that file is missing, the shell prints a warning that
says how to reapply the theme.

### SSH key export (`scripts/ssh-export.sh`)

Run it by hand when you want to take some SSH keys to another machine. No setup script
calls it.

```bash
./scripts/ssh-export.sh                               # usage and your key names
./scripts/ssh-export.sh -o ~/ssh-keys.tar.gpg KEY_NAME
```

It writes the keys you name, with their `.pub` files, into one passphrase-encrypted
archive. It never overwrites a file or writes inside a Git repository. Keep the output out
of folders that sync to a cloud service. Import steps are in
[docs/migration.md](migration.md).

## Tests

```bash
./test.sh                        # health checks of this Mac plus the test suites
./tests/test-brewfile.sh         # or run one suite on its own
./tests/test-setup-menus.sh      # the questions of the Dock, macOS, SSH and tmux scripts
```

`dot.sh` has it as "Run the test suite". The suites use scratch folders and stand-ins; the
health checks only read.

**Trying a setup script without changes:** `dock-config.sh`, `macos-defaults.sh`,
`ssh-config.sh` and `tmux-config.sh` take `--dry-run`. Their questions are `fzf` lists
(numbered without `fzf`); `Esc` keeps the safe default or skips.

## Keeping the repository safe to publish

This repository is public and has one author. Nothing here may hold a secret, a personal
address or a home folder with a real name, and every commit is by the same person, under
GitHub's noreply address. These checks keep it so:

```bash
./scripts/install-git-hooks.sh        # once per clone: checks run before every commit
./tests/test-public-safe.sh           # the same rules over all files and commits (CI runs it too)
./scripts/apply-rulesets.sh --dry-run # the branch rules and repository settings, as code
./scripts/apply-rulesets.sh           # apply them (gh signed in as the owner)
```

- **Before a commit** (`.githooks/`): the author must be the noreply identity; files that stay
  local (`.env`, keys, `ssh_config`, `gitconfig`, tokens) and `gitleaks` findings stop the
  commit; so does a `Co-Authored-By` line.
- **In CI:** `tests/test-public-safe.sh` checks every commit's author, every file for keys,
  tokens, real addresses, home folders and IPs, and runs `gitleaks` over files and history.
- **Words only you know** (a family name, your account name) go in
  `~/.config/dotfiles/public-denylist`, one per line. It lives outside the repository, so
  the words are never written here. The hooks and the test fail when one appears.
- **Branch rules** (`scripts/apply-rulesets.sh`): no deleting or force-pushing the default
  branch, a straight history, changes only through a squash-merged pull request, and the
  `test` check must pass. Secret scanning and push protection are switched on.

**Pushing and merging without surprises**

- `pre-push` refuses a push to any repository but `V01DL1NG/dotfiles`, a force-push, a direct
  push to `main` (once it exists), and any push while the safety test fails. Changes go
  through a branch and a pull request.
- `scripts/pr-merge.sh <number>` merges only a pull request that is open, not a draft,
  conflict-free and fully green. It merges the exact commit it showed you, and for changes
  to `.github/`, `.githooks/` or the safety scripts it makes you type the number after
  reading `gh pr diff <number>`.
- **Actions:** one workflow, on pull requests only (no schedule, no `pull_request_target`),
  read-only token, no secrets, actions pinned to a commit, a 20-minute limit, and older runs
  cancelled by a newer push. `tests/test-workflows.sh` enforces this; Dependabot proposes
  newer pinned actions weekly. `apply-rulesets.sh` also sets the repository's Actions
  permissions (read-only token, GitHub's own actions only, outside contributors need your
  approval).

`--no-verify` skips the hooks on your machine, but not CI or the branch rules.

## File Structure

```
dotfiles/
├── bootstrap.sh                    # new Mac setup (asks for a newer bash)
├── dot.sh                          # one menu for everything here
├── bootstrap-server.sh             # curl-installable headless Linux server setup
├── install-all.sh                  # full setup (tools, theme, git, nvim, ssh, tmux)
├── choose-profile.sh               # theme picker: colour set + style (copies files)
├── update.sh                       # pull latest + smart non-destructive re-apply
├── role.sh                         # machine role manager (apply / remove / list / status)
├── doctor.sh                       # health check — tools, configs, git, fonts, roles
├── test.sh                         # runs the checks and test suites
├── Brewfile                        # curated package list for a new Mac
├── README.md
│
├── themes/
│   ├── colours/                    # one file per colour set
│   ├── styles/                     # simple, slabs, matrix
│   └── apps/                       # colour templates shared by all styles
│
├── shell/
│   ├── zshrc.in                    # shell code shared by all themes
│   └── engines/                    # prompt code: oh-my-posh, plain
│
├── roles/                          # role snippets appended to ~/.zshrc
│                                   # work, personal, server, secrets, ai, dev, keys
│
├── Brewfile.d/                     # presets: core, dev, security; your own stay untracked
├── dock/                           # example.txt; your work.txt and personal.txt stay untracked
│
├── config/                         # config files the setup links to
│   ├── fastfetch/                  # ff: layout, art and the art scaler
│   ├── tmux.conf
│   ├── player.toml                 # settings for mmm
│   ├── karabiner/                  # Karabiner-Elements
│   ├── rectangle.conf              # window shortcuts
│   ├── init.lua                    # neovim
│   ├── gitconfig.template          # git defaults (copied to the untracked gitconfig)
│   └── statusline-skeleton-config.json
│                                   # your gitconfig, ssh_config and
│                                   # statusline-config.json live here too, untracked
│
├── setup/                          # one script per thing to set up
│   ├── tools-config.sh             # terminal tools
│   ├── git-config.sh
│   ├── nvim-config.sh
│   ├── ssh-config.sh
│   ├── fastfetch-config.sh
│   ├── tmux-config.sh
│   ├── font-config.sh              # Nerd Font detection and terminal font setup
│   ├── karabiner-config.sh         # Karabiner-Elements config
│   ├── rectangle-config.sh         # window shortcuts
│   ├── spotify-config.sh           # spotify_player setup and sign-in
│   ├── macos-defaults.sh           # curated macOS system settings
│   ├── dock-config.sh              # role-aware Dock layouts
│   ├── touchid-sudo.sh             # Touch ID for sudo, also in tmux
│   └── statusline-customize.sh     # Claude Code status line setup
│
├── scripts/
│   ├── profile.sh                  # profile container manager (export / pack / import)
│   ├── brewfile-maker.sh           # build and edit presets
│   ├── brew-audit.sh               # compare this Mac with the Brewfile
│   ├── ssh-export.sh               # manual encrypted SSH key export
│   ├── sp.sh                       # Spotify from the shell: mmm sp, plus find and dash
│   ├── sp-find.sh                  # search Spotify (sp find)
│   ├── snapshot.sh                 # capture environment state
│   ├── now-playing.sh              # status bar track
│   ├── theme-preview.sh            # preview in the theme picker
│   ├── tmux-sessionizer.sh         # session and directory picker
│   ├── tmux-command-box.sh         # tmux command popup
│   └── lib/                        # shared helpers: platform, menus, themes, picker, backups, role blocks,
│                                   # layout repair, mmm install
│
├── tests/                          # the test suites
└── docs/
    ├── HANDBOOK.md                 # practical usage guide for every tool
    ├── bootstrap.md                # runbook for a fresh Mac
    └── migration.md                # new Mac checklist
```
