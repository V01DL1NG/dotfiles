# Shell Config Handbook

A practical guide to using every tool in your terminal setup.

---

## Zsh

### Vi Mode

You're always in one of two modes:

- **Insert mode** (beam cursor) — type normally
- **Normal mode** (block cursor) — press `Esc` to enter

Normal mode commands:

```
h/l         move left/right
b/w         jump back/forward one word
0/$         jump to start/end of line
x           delete character
dw          delete word
dd          clear entire line
ci"         change inside quotes
i/a         back to insert mode (at/after cursor)
I/A         insert at start / append at end
```

### History

```
Up/Down     search history matching anywhere in the command (not just prefix)
Ctrl-R      open atuin — full history TUI with timestamps, exit codes, directory
```

Prefix a command with a space to keep it out of history.

Inside atuin (`Ctrl-R`):

```
Type        filter results
Ctrl-R      toggle scope: global history vs current directory only
Ctrl-D      delete entry
Enter       run selected command
Esc         cancel
```

### Directory Navigation

```
..              go up one directory (autocd)
~/code          cd without typing cd (autocd)
cd -            toggle between last two directories
cd -2           jump to 2nd directory in stack (autopushd)
dirs -v         show full directory stack with indices
```

### zoxide (smart cd)

zoxide learns which directories you visit most often. After a few uses it lets you jump anywhere with a partial name:

```
z proj          cd to ~/code/projects (or wherever you go most)
z dot conf      jumps to the best match containing "dot" and "conf"
zi              interactive picker — fzf over your frecency list
```

After a few days you'll stop thinking about paths entirely.

### Autosuggestions

As you type, you'll see ghost text from your history. Press:

```
Right arrow     accept the full suggestion
Ctrl-E          accept the full suggestion (alternative)
```

### Syntax Highlighting

Commands are colored as you type:

- **Bold lavender** — valid command/alias
- **Violet underline** — unknown command (typo?)
- **Cyan** — quoted strings
- **Yellow** — globs (`*.txt`)

---

## zoxide (smart cd)

zoxide tracks how often and how recently you visit each directory (frecency). The more you use a directory, the easier it is to jump to:

```bash
z dotfiles          # jumps to ~/code/dotfiles
z code proj         # matches a dir containing both "code" and "proj"
zi                  # interactive: fzf picker over your history
```

You still use `cd` normally — zoxide learns from every directory change.

---

## direnv

Place a `.envrc` file in any project directory — it loads automatically on `cd` and unloads when you leave.

```bash
# .envrc example
export DATABASE_URL=postgres://localhost/mydb
export API_KEY=dev-key-123
export PATH="$PWD/bin:$PATH"
layout python3          # auto-activate a .venv virtualenv
```

```
direnv allow    permit the current .envrc (required on first use or after edits)
direnv deny     block the current .envrc
direnv edit     open .envrc in $EDITOR, then auto-allow on save
direnv status   show what is currently loaded
```

Never manually `source .env` again. When you `cd` out of the directory, the variables are unloaded automatically.

---

## fzf (Fuzzy Finder)

```
Ctrl-T      fuzzy find files (fd-powered, bat preview on the right)
Alt-C       fuzzy cd into a directory (left Option+C on Mac — see iTerm2 below)
```

`Ctrl-R` is now handled by **atuin** (see History above) for a richer experience.

Inside fzf:

```
Type        filter results as you type
Up/Down     navigate results
Enter       select
Esc         cancel
Tab         multi-select (where supported)
```

`Ctrl-T` uses `fd` under the hood — it respects `.gitignore` and is much faster than `find` on large repos.

---

## bat (cat replacement)

```
cat file.py         syntax-highlighted output
catp file.py        same but with a pager (for long files)
rawcat file.py      original cat (for piping to grep, wc, etc.)
man git             man pages are now colored via bat
```

bat auto-detects the language from the file extension. The theme matches gruvbox-dark.

---

## eza (ls replacement)

```
ls          file list with icons
ll          detailed list (permissions, size, dates)
lt          tree view (2 levels deep)
```

All commands show file type icons. `ll` shows git status per file.

---

## lazygit

Launch with `lg` in any git repo.

```
Panel navigation:
  1-5         switch panels (files, branches, commits, stash, status)
  h/l         switch panel sections
  j/k         navigate within a panel

Common actions:
  Space       stage/unstage a file
  c           commit staged changes
  p           push
  P           pull
  b           checkout branch
  n           new branch
  /           filter/search
  ?           show all keybindings
  q           quit
```

Stage individual lines: select a file, press `Enter` to see the diff, then `Space` on specific lines/hunks.

---

## btop (system monitor)

Launch with `top`.

```
Navigation:
  Up/Down     select process
  Left/Right  change sort column
  Enter       show process details
  Tab         cycle between CPU, memory, network, disk views

Actions:
  k           kill selected process
  f           filter processes
  /           search processes
  Esc         clear filter/search
  q           quit
```

For a quick memory check without opening btop, use `meminfo`.

---

## Git

### Delta Diffs

Every `git diff`, `git show`, `git log -p` now shows side-by-side syntax-highlighted diffs automatically. Navigate with:

```
n/N         jump to next/previous file in diff
q           quit the pager
/pattern    search within the diff
```

### Aliases

```
git st          short status with branch info
git lg          pretty commit graph of all branches
git last        details of the last commit
git branches    branches sorted by most recently used
git amend       add staged changes to last commit (keep message)
git undo        undo last commit, keep all changes staged
```

### Workflow Tips

```bash
# Quick save
git add file.py
git commit -m "fix: resolve login bug"

# Oops, forgot a file
git add forgotten.py
git amend

# That commit was wrong, undo it
git undo

# See what happened recently
git lg

# Which branches have I been working on?
git branches
```

`git pull` rebases by default (no merge commits). `git push` auto-sets the upstream (no `-u origin branch` needed).

### Rerere

If you resolve a merge conflict, git remembers the resolution. Next time the same conflict appears, it's auto-resolved.

---

## Tmux

### Starting and Sessions

```bash
tmux                    start new session
tmux new -s work        start named session
tmux ls                 list sessions
tmux attach -t work     reattach to session
tmux kill-session -t work
```

Faster, with the `keys` role applied: type `t` (or press `Ctrl+a f` inside tmux) to fuzzy-pick a running session or a recently visited directory. Picking a directory creates a session named after it, or switches to it if it already exists.

All commands below use the prefix `Ctrl+a` (press Ctrl+a, release, then the key).

### Now Playing

The status bar shows the track playing in Spotify or Music, on SoundCloud in a browser, or
in another app that tells macOS what it plays. Nothing shows while everything is paused.
Browser media shows only when a SoundCloud tab's title contains the track name.

**Media player.** Press `Ctrl+a P`, or click the media part of the bar: the soundwave in the
`matrix` style, `♪` in `slabs`, the track name in `simple`. It opens `mmm` (needs tmux 3.3+;
clicking needs 3.4+ and mouse support). Add it once with `./update.sh add player`.

**Spotify sign-in.** Search, your library, likes and playlists in `mmm` use
[`spotify_player`](https://github.com/aome510/spotify-player), a third-party app that needs
Spotify Premium. It works in the background; the menu does not open it. Set it up once:

```bash
./setup/spotify-config.sh            # install and sign in; safe to run again
./setup/spotify-config.sh --status
```

It asks before signing in, keeps the sign-in files readable only by you, and works around a
sign-in bug in `spotify_player` 0.25.2
([#1114](https://github.com/aome510/spotify-player/issues/1114)): that version may open one
extra page saying `redirect_uri: Not matching configuration`. Close it and carry on.
To sign in again, delete `~/.cache/spotify-player` and run the script.

Its logs are in `~/.cache/spotify-player`. It uses a shared app ID by default, so Spotify may
rate-limit it, which makes it slow to load. `no playback found` in a log means Spotify had
nothing active: start a track in the Spotify app first.

Signing in gives it broad access to your account: playback, private playlists and listening
history, and changes to playlists, library and follows. It signs in under Spotify's own app
ID and another player's (`ncspot`), so the approval pages may not name `spotify_player`.
It keeps the sign-ins in `~/.cache/spotify-player`. To stop using it, delete that folder,
and remove the access in your Spotify account settings.

### Command Box

```
Ctrl+a :        open the command box — a small box in the middle of the screen
Enter           run what you typed (join several commands with ;)
Up / Down       previous commands
Esc             close without running anything
Ctrl+a Ctrl+p   tmux's built-in prompt on the status line (has Tab completion)
```

The box runs tmux commands such as `rename-window build` or `split-window -h` on the pane you were in. If a command prints something (`list-keys`, `show-options -g`), the output opens in that pane as a scrollable view; press `q` to close it. If a command is wrong, the error stays in the box until you press a key.

The box has no Tab completion of command names; use `Ctrl+a Ctrl+p` when you want that.

### Windows (tabs)

```
Ctrl+a c        create new window
Ctrl+a ,        rename current window
Ctrl+a n/p      next/previous window
Ctrl+a 1-9      go to window by number
Ctrl+a &        close window
```

Each window is labelled in the status bar with the folder its active pane is in. Once you rename a window (`Ctrl+a ,`), the bar shows that name instead. To go back to folder names for a window, press `Ctrl+a :` and run `set -w automatic-rename on`.

### Panes (splits)

```
Ctrl+a |        split vertically (side by side)
Ctrl+a -        split horizontally (top/bottom)
Ctrl+a h/j/k/l  navigate panes (vim-style)
⌥ h/j/k/l       navigate panes without the prefix (left Option; also crosses nvim splits)
Ctrl+a H/J/K/L  resize pane — keep tapping the letter, no need to repeat the prefix
Ctrl+a x        close current pane
Ctrl+a z        toggle pane zoom (fullscreen a pane)
Ctrl+a Space    cycle pane layouts
Ctrl+a g        lazygit in a popup, in the current pane's directory
```

### Copy Mode

```
Ctrl+a [        enter copy mode (scroll/select)
v               start selection (in copy mode)
y               copy selection to clipboard
q               exit copy mode
```

You can also select text with the mouse — it auto-copies to clipboard.

Without the mouse:

```
Ctrl+a [        enter copy mode, then:
  ?  /          search backwards / forwards for text on screen
  v  then  y    select, then copy to the clipboard
Ctrl+a m        toggle mouse support off/on (handy for practising without it)
```

### Session Persistence

Sessions survive terminal crashes and reboots:

```
Ctrl+a Ctrl+s   save all sessions (resurrect)
Ctrl+a Ctrl+r   restore sessions (resurrect)
```

**What a snapshot holds.** Windows, panes, their directories and running commands, in a
folder only you can read. What is on screen is never saved, on purpose. A command typed with a
secret in its arguments would still be recorded while it runs.

Continuum auto-saves every 15 minutes and auto-restores when tmux starts.

### Reload Config

```
Ctrl+a r        reload tmux.conf (see changes immediately)
```

---

## Window management (Rectangle)

For getting around all of macOS and your browser without a mouse, see [keyboard-handbook.md](keyboard-handbook.md).

Move and resize windows from the keyboard. The shortcuts live in `config/rectangle.conf`.

```bash
./setup/rectangle-config.sh --dry-run   # show them
./setup/rectangle-config.sh             # apply (backs up your current settings)
```

The first time, allow Rectangle in System Settings → Privacy & Security → Accessibility.

`⌃⌥` is Control + Option:

| Window goes to | Keys |
|---|---|
| left, bottom, top, right half | `⌃⌥` + `h` `j` `k` `l` |
| top left, top right, bottom left, bottom right | `⌃⌥` + `u` `i` `n` `m` |
| left, centre, right third | `⌃⌥` + `d` `f` `g` |
| left or right two thirds | `⌃⌥` + `e` `t` |
| full screen / centre / where it was | `⌃⌥` + `Return` / `c` / `Delete` |
| next or previous screen | `⌃⌥⌘` + `l` / `h` |

Left `⌥` + `h/j/k/l` without Control still moves between tmux panes and Neovim splits.
To change a shortcut, edit the file and run the script again. Changes made in Rectangle's
own settings are replaced the next time you run it. Rectangle does not switch focus
between windows.

---

## Neovim

### Getting Around

```
Leader key = Space

Space ff        find files (fuzzy)
Space fg        live grep across project
Space fb        switch between open buffers
Space fh        search help docs
Space n         toggle file explorer (nvim-tree)
Space e         jump to the file explorer
Ctrl+h/j/k/l    move between splits
⌥ h/j/k/l       move between splits AND out into tmux panes (left Option)
Space           (hold) which-key popup shows all bindings
```

### Layout

The editor is laid out like VS Code, in your theme's colours (Street Punk without one): the file sidebar on the
left, a tab for each open file, the file's folder and name above the text, and a status
bar with the mode, Git branch, errors and warnings, and the cursor position.

- **Tabs:** click one to switch to it. Click its × (or right-click the tab) to close it.
  A file with unsaved changes is never closed this way.
- **Sidebar:** it opens when you start Neovim with a file or folder, with the cursor in
  the file. It stays closed for Git commit and rebase messages, when comparing files, for
  piped text, and in windows under 100 columns. `Space n` opens or closes it any time.
- **Quitting:** `:q`, `:wq`, `ZZ` and `Space q` on the last file also close the sidebar.
  With unsaved changes Neovim stays open, as before. `:bdelete` and `:close` never quit.

### File Explorer (nvim-tree)

```
Space n         toggle sidebar
Space e         move the cursor into the sidebar
Enter           open file
a               create new file/directory
d               delete
r               rename
c/p             copy/paste
R               refresh
```

### LSP (code intelligence)

These work when an LSP server is active (Lua, Python, TypeScript):

```
gd              go to definition
gr              find all references
K               hover docs (show type/signature)
Space rn        rename symbol across project
Space ca        code action (quick fixes, refactors)
[d / ]d         previous/next diagnostic (error/warning)
```

### Completion

Completion pops up automatically. Navigate with:

```
Ctrl-Space      trigger completion manually
Ctrl-N/Ctrl-P   next/previous suggestion
Enter           accept suggestion
Ctrl-E          dismiss
Ctrl-B/Ctrl-F   scroll docs in completion popup
```

### Editing

```
Space w         save file
Space q         quit
Space Q         force quit (discard changes)
Space /         toggle comment (works in visual mode too)
< / >           indent/dedent in visual mode (stays selected)

Leap (quick jump):
s{char}{char}   jump to any two-character match on screen
```

### Auto-pairs

Brackets and quotes auto-close:

```
Type (          get ()  with cursor inside
Type "          get ""  with cursor inside
Type {          get {}  with cursor inside
Backspace       deletes both if empty pair
```

### Git Hunks (gitsigns)

Change indicators appear in the gutter (`+` added, `~` changed, `-` deleted). Navigate and act on them without leaving the file:

```
]c              next hunk
[c              previous hunk
Space hs        stage hunk under cursor
Space hr        reset hunk (discard changes)
Space hb        inline git blame for current line
Space hd        diff this file against HEAD
```

Tip: use `Space hs` to stage individual hunks, then commit — a cleaner alternative to `git add -p` without leaving nvim.

### Mason (LSP manager)

```
:Mason          open Mason UI
                i = install, u = update, X = uninstall
```

Mason auto-installs lua_ls, pyright, and ts_ls on first launch.

---

## SSH

Run `./setup/ssh-config.sh` to configure SSH interactively. The script guides you through four stages and generates `~/.ssh/config` via a symlink to `config/ssh_config` in this repo (generated on your machine, not tracked).

### Setup

```bash
./setup/ssh-config.sh          # interactive TUI
./setup/ssh-config.sh --status # diagnose current state
```

**Stage 1 — Auth method:**
- **1Password agent only** — uses 1Password's SSH agent socket (`~/.1password/agent.sock`). Requires 1Password app with SSH agent enabled in Settings → Developer.
- **File-based keys only** — uses `~/.ssh/<name>` key files.
- **1Password with file-based fallback** *(recommended)* — agent tried first; file key used if agent unavailable.

**Stage 2 — Connection settings:**
- Connection multiplexing (reuse connections — faster Git/SCP)
- Hash known hosts (security hardening)
- Keepalive interval (60s default)
- ControlPersist duration (600s default)

**Stage 3 — Key generation:**
Skipped if 1Password-only auth is chosen or a key already exists. Otherwise prompts for key name, type (`ed25519` recommended), comment, and passphrase.

**Stage 4 — Write + apply:**
Generates `ssh_config`, symlinks `~/.ssh/config`, and optionally runs `ssh-keygen`.

### Status

```bash
./setup/ssh-config.sh --status
```

Reports: symlink state, `~/.ssh` permissions, sockets dir, 1Password agent socket, key fingerprints, auth method.

### Host Aliases

Add shortcuts directly in `config/ssh_config` in this repo. Re-running `./setup/ssh-config.sh` overwrites the whole file, including your aliases, and `config/ssh_config` is not tracked by git, so copy them somewhere safe first:

```
Host myserver
    HostName 192.168.1.100
    User admin
    Port 2222
```

Then just `ssh myserver` instead of `ssh -p 2222 admin@192.168.1.100`.

### Connection Multiplexing

Your first SSH to a host opens a connection. Subsequent SSH/SCP/Git operations to the same host reuse it — instant connections with no re-authentication.

```bash
ssh user@host           # first connection (normal)
ssh user@host           # instant (reuses connection)
scp file user@host:~    # instant (reuses connection)
```

Connections persist for 10 minutes (600s) after the last use.

---

## iTerm2

The theme installs two dynamic profiles: **Dotfiles** (solid) and **Dotfiles Glass** (20%
transparency with blur, good for reading docs behind the window). Select one once
(Settings > Profiles > Other Actions > Set as Default). Switching themes updates both.

### Option keys

The two Option keys do different jobs in these profiles:

| Key | Behaviour | Use it for |
|-----|-----------|------------|
| **Left ⌥** | sends Esc+ (acts as Alt/Meta) | `⌥h/j/k/l` pane movement, `⌥C` directory picker |
| **Right ⌥** | normal | typing symbols and accented characters, on any keyboard layout |

Only iTerm2 is affected; Option behaves as usual in every other app. The profiles in this repo set this. If yours was installed before they did, apply it again
with `./choose-profile.sh`. In an iTerm2 dynamic profile of your own, add
`"Option Key Sends": 2` and `"Right Option Key Sends": 0` to its JSON. In a profile made
in iTerm2 itself, open Settings > Profiles > Keys and set Left Option key to Esc+ and
Right Option key to Normal.

To undo it: set the Left Option key to Normal.

---

## Nerd Font (FiraCode)

The `slabs` and `matrix` styles use Nerd Font glyphs. If you see `?` boxes or garbled characters, the font is either not installed or your terminal isn't configured to use it.

### Quick check

```bash
./doctor.sh
```

Look for the "Nerd Font (FiraCode)" section. It reports:
- Whether the font files are installed
- Whether each installed terminal is configured to use FiraCode Nerd Font

### Install the font

```bash
brew install --cask font-fira-code-nerd-font
# if no terminal lists it (macOS did not register it), install it for all users:
brew reinstall --cask font-fira-code-nerd-font --fontdir=/Library/Fonts
# then quit and reopen the terminal
```

### Configure your terminals

```bash
./setup/font-config.sh          # interactive — detect and fix
./setup/font-config.sh --status  # check only, no changes
```

For iTerm2 and Ghostty/Kitty, the font is set by your theme. If it's misconfigured, re-run:

```bash
./choose-profile.sh   # iTerm2, Ghostty and Kitty
```

For VS Code, `font-config.sh` updates `settings.json` directly. If your settings file uses JSONC (comments or trailing commas), add the line manually:

```json
"terminal.integrated.fontFamily": "FiraCode Nerd Font"
```

---

## Extra tools

All four come with the Brewfile. Every theme also puts Homebrew on `PATH` if the shell
does not have it yet.

| Command | What it does |
|---|---|
| `y` | opens the yazi file manager; on quit the shell moves to the folder you were in (needs `yazi`) |
| `rg <pattern>` | fast search through files (ripgrep), also used by Neovim Telescope |
| `tldr <command>` | short usage examples (installed as `tlrc`) |
| `fastfetch` | system summary; `ff` shows it with art ([setup](REFERENCE.md#fastfetch-ff--fastfetch-configsh)) |

### Exporting SSH keys

`scripts/ssh-export.sh -o OUTPUT KEY...` packs the keys you name into one
passphrase-encrypted file. It is run by hand only. See step 11 of
[docs/migration.md](migration.md) for importing them.

---

## Brewfile

Recreate your full tool setup on a new Mac:

```bash
brew bundle install --file=~/code/dotfiles/Brewfile
```

The Brewfile is a curated list. After installing new packages, see how this Mac differs from it:

```bash
./scripts/brew-audit.sh
```

A package in a preset in `Brewfile.d/` counts as listed. For personal apps that should never be
in the repo, `./scripts/brew-audit.sh --ignore steam cask:kodi` writes
`~/.config/dotfiles/brew-ignore` (outside the repository); `doctor.sh` honours it too.

Add the packages you want to keep by hand. `./scripts/brew-audit.sh --fix` appends every untracked
package it finds, so review the diff before committing. Do not regenerate the file with a
Homebrew dump: that overwrites the list and can bring dropped packages back.

---

## Themes

A theme is a colour set plus a style.

```bash
./choose-profile.sh                    # picker with a preview
./choose-profile.sh green matrix       # install directly
./scripts/profile.sh list              # colour sets and styles
```

Files are **copied** to your home directory — not symlinked. Edit them freely; your repo
copy stays untouched. After switching, run `source ~/.zshrc` or open a new terminal.

### Adding a colour set

One file, and no script needs editing:

```bash
cp themes/colours/streetpunk.conf themes/colours/mytheme.conf   # then edit it
./tests/test-themes.sh                 # builds every colour set with every style
./choose-profile.sh mytheme slabs
```

The name may use lowercase letters, digits and hyphens. The file holds `key=value` lines
and is read as text, never run. It needs `title`, `description`, `order` and every colour
that `streetpunk.conf` has, each as `#rrggbb`. `accent` and `accent2` are the two strong
colours; `bg`, `panel`, `slab` and `select` are backgrounds; `deco` is for borders only.
The tests check that text stays readable, but only for the built-in sets, so add your name
to `SETS` in `tests/test-themes.sh` to check yours.

### Adding a style

A style is a folder in `themes/styles/`:

| File | Holds |
|------|-------|
| `style.conf` | `title`, `description`, `engine` (`plain` or `oh-my-posh`), `order`, `history_header`, `nvim_icons` (`yes`/`no`), `nvim_separators` (`none`/`slant`/`bracket`) |
| `tmux.conf` | the tmux theme |
| `prompt.omp.json` | the prompt, for `oh-my-posh` styles |

Templates use `@name@` for a colour, `@name:hex@` for it without `#`, and `@name:iterm@`
for iTerm2's components. An unknown name stops the build. Colour templates shared by all
styles are in `themes/apps/`.

A `tmux.conf` theme may set only options that `config/tmux.conf` gives a default, so
that switching back leaves nothing behind. The status bar comes from the options
`@seg_session`, `@seg_nowplaying` and `@seg_clock`; the command box from
`@popup_border` and `@popup_style`.

### Changing shared shell code

Aliases, functions, options and plugins are the same in every theme and live in `shell/zshrc.in`. Prompt setup lives in `shell/engines/`. Apply a change with `./update.sh`, or `./choose-profile.sh <colours> <style>`. For a change that is only for one machine, use `~/.zshrc_local`.

---

## Machine Roles

Roles are zsh snippets that append to your `~/.zshrc` without touching anything else. You can stack multiple roles and remove them cleanly at any time.

```bash
./role.sh apply  work      # append the work role
./role.sh apply  personal  # stack personal on top
./role.sh status           # see which roles are active
./role.sh remove work      # cleanly strip the work block
./role.sh list             # show all available roles + descriptions
```

### work role

Adds stubs for a corporate proxy (commented out — fill in your org's URL) and a reminder alias for setting your work git identity:

```bash
# after applying, edit ~/.zshrc to uncomment:
export http_proxy="http://proxy.corp.example.com:8080"
export https_proxy="$http_proxy"

# one-time git setup:
git config --global user.email you@company.com
```

### personal role

Adds project navigation shortcuts and a daily note helper:

```bash
proj          # cd ~/code
dot           # cd ~/code/dotfiles
note          # open today's ~/notes/YYYY-MM-DD.md in $EDITOR
```

### server role

Makes the setup degrade gracefully on machines where GUI tools aren't installed:

- Falls back to system `ls`, `cat`, `top` if `eza`/`bat`/`btop` are absent
- Sets `HISTSIZE=200000` for long-running sessions
- Opt-in ASCII prompt: set `SERVER_ASCII_PROMPT=1` before sourcing `.zshrc`

### keys role

Makes the shell keyboard-first. Apply with `./role.sh apply keys`, remove with `./role.sh remove keys`.

```bash
vi / vim      # open nvim ($EDITOR and $VISUAL are set to nvim too)
t             # tmux session picker: running sessions + recent directories
dex           # pick a running container, open a shell in it
dex ls /app   # ...or run one command in it
dlog          # pick any container, follow its logs
dc            # docker compose
bi [query]    # fuzzy-find a formula or cask (with info preview), install it
bu [query]    # same over what you have installed, uninstall it
fkill         # pick processes to stop (fkill -9 to force)
reload        # restart the shell after editing ~/.zshrc
```

In every picker: type to filter, `Enter` to confirm, `Tab` to select several (`bi`, `bu`, `fkill`), `Esc` to cancel — cancelling never runs anything.

It also adds to vi mode on the command line:

```
v             (normal mode) edit the current command in nvim; :wq puts it back
ci"  da(  yi[ text objects for quotes and brackets
Ctrl-A/E      (insert mode) jump to start / end of line
```

`v` replaces zsh's own visual mode on the command line. `dc` shadows the rarely used `dc` calculator; run `command dc` if you need it.

### How roles work

Each `role.sh apply` appends a clearly-marked block to `~/.zshrc`:

```
# <<< role:work >>>
... work role content ...
# <<< /role:work >>>
```

`role.sh remove` uses awk to strip the block precisely, then collapses any blank lines left behind. A timestamped backup of `~/.zshrc` is always taken before any modification.

Installing or updating a theme replaces `~/.zshrc`; complete role blocks are carried over. A block with no end marker is not, and you get a warning naming it, so copy it from the backup.

### Install path and local overrides

There is one install path: `bootstrap.sh`, or `./install-all.sh [colours style]` from a clone. To switch themes, run `./choose-profile.sh`.

Keep machine-specific lines in `~/.zshrc_local`. Every theme loads it at its end (applied role blocks come after it) and nothing overwrites it. To turn off the background Atuin sync, set `ATUIN_SYNC=0` in `~/.zshenv`; `~/.zshrc_local` loads too late for that. `./update.sh` never replaces a locally edited file without asking, and a `~/.zshrc` with roles counts as edited.

**Coming from the old symlink layout:** after pulling this change, run `./choose-profile.sh <colours> <style>` once. It replaces the old links with local copies. `./update.sh` also does this, but the first run after the pull still executes the old script.

Backups sit next to the original file. iTerm2 profile backups go to `~/.dotfiles-backups/iterm2-dynamic-profiles/`, because iTerm2 loads every file in `DynamicProfiles/`. `./scripts/profile.sh rollback` finds both.

---

## macOS System Defaults

`macos-defaults.sh` applies a curated set of macOS system preferences via `defaults write` — things like fast key repeat, tap-to-click, and sane Finder behaviour. No `sudo` required.

```bash
./setup/macos-defaults.sh                  # interactive: choose a preset, then fine-tune in fzf
./setup/macos-defaults.sh minimal          # apply 9 essential settings, no interaction
./setup/macos-defaults.sh opinionated      # apply all 34 settings, no interaction
./setup/macos-defaults.sh --dry-run        # preview what would change (nothing written)
./setup/macos-defaults.sh minimal --dry-run
```

### Presets

| Preset | Settings | What it covers |
|--------|----------|----------------|
| **minimal** | 9 | Fast key repeat, tap-to-click, show file extensions, no `.DS_Store` on network/USB, expanded save/print panels, screenshots to `~/Desktop/Screenshots` |
| **opinionated** | 34 | Everything in minimal, plus: Dock auto-hide, hidden files, full path in Finder title, 24-hour clock, Safari developer menu, TextEdit plain text, full keyboard access, and more |

### Interactive mode

Run with no arguments for the full experience:

1. Pick a starting point — Minimal, Opinionated, or Custom (nothing pre-selected)
2. An fzf checklist opens with your preset pre-selected — toggle anything on or off with `Space`
3. Press `Enter` to apply; affected services restart automatically

If fzf isn't installed, you get a plain preset menu instead.

### Keyboard-first entries

Two entries in the Keyboard category help when you want to stay off the mouse:

- **Full keyboard access** — `Tab` reaches every button and control in dialogs, not just text fields.
- **Key repeat in VS Code** — holding a key repeats it in VS Code only (useful with a Vim extension). The accent popup you get from holding a letter is left on everywhere else, so typing accented characters is unaffected.

### What gets restarted

Only the services relevant to your selected settings are restarted — Finder, Dock, SystemUIServer, ControlCenter, Safari. Keyboard settings require a logout to take full effect; the script reminds you.

### macOS version notes

- **24-hour clock** — skipped on macOS 13+; configure in System Settings → General → Language & Region instead
- **Safari settings** — silently ignored on macOS 13+; enable developer tools manually in Safari Settings → Advanced

---

## doctor.sh

Run `./doctor.sh` from the repo at any time to check your setup:

```bash
./doctor.sh                     # every check, then the commands that fix what it found
./doctor.sh --quiet             # only what needs attention
./doctor.sh --only tmux,drift   # just those sections
./doctor.sh --list              # the section names
```

Checks and reports (✓ pass / ! warning / ✗ fail):

- **Homebrew** — installed and working
- **Prompt engine** — auto-detected from `~/.zshrc`; binary and theme file present
- **Shell tools** — fzf, fd, bat, eza, lazygit, btop, zoxide, atuin, direnv, delta
- **Zsh plugins** — autosuggestions, syntax-highlighting, history-substring-search
- **Config files** — `~/.zshrc`, `~/.gitconfig`, `~/.tmux.conf`, `~/.config/nvim/init.lua`
- **Git identity** — `user.name` and `user.email` configured
- **FiraCode Nerd Font** — present in `~/Library/Fonts` or `/Library/Fonts`
- **iTerm2 profiles** — DynamicProfiles directory and JSON files
- **macOS defaults** — Screenshots directory exists, KeyRepeat is fast
- **tmux** — `~/.tmux.conf` is linked to a checkout, the config parses (on a throwaway server,
  yours is never touched), the running tmux has loaded the current config (the config stamps
  `@dotfiles_loaded_at`), and `prefix P` opens `mmm` once it is installed
- **Brewfile drift** — what is installed but not listed, and the reverse
- **Active roles** — which roles are currently applied to `~/.zshrc`

Exits with code 1 if any checks fail, so it's safe to use in scripts.

---

## Profile Containers

A container is a single portable `.profile.sh` file with your config files embedded. Send it to a teammate and they can rebuild your exact setup with one command.

### Creating containers

```bash
# Pack a theme
./scripts/profile.sh pack velvet slabs -o velvet.profile.sh
./scripts/profile.sh pack catppuccin slabs --name "Team Default" -o team.profile.sh

# Export your own live config (captures your edits too)
./scripts/profile.sh export --name "My Setup" --desc "Personal tweaks" -o mine.profile.sh

# List colour sets and styles
./scripts/profile.sh list
```

### Installing a container

With the repo, use `profile.sh`. It reads the container as data and never runs it:

```bash
./scripts/profile.sh info team.profile.sh     # what it holds and where it would go
./scripts/profile.sh diff team.profile.sh     # how that differs from your files
./scripts/profile.sh import team.profile.sh   # install
./scripts/profile.sh fetch <gist-url>         # download, show, then ask
```

It refuses a container that would write anywhere but `~/.zshrc`, `~/.p10k.zsh`,
`~/oh-my-posh/`, iTerm2's `DynamicProfiles/`, the Ghostty and Kitty config files, or `~/.tmux.theme.conf`. That
does not make its contents safe: a `~/.zshrc` runs when you open a shell, and terminal and
prompt configs can start programs too. Read the `diff` before installing, and install only
from people you trust.

Without the repo, `bash team.profile.sh` installs it. **That runs the file as a program,**
and so does `bash team.profile.sh --info`. Use it only for files you made or fully trust.

Installing will:
1. Check for the required prompt engine (oh-my-posh or Powerlevel10k) and `brew install` it if missing
2. Back up any existing configs with a timestamp before overwriting
3. Copy files locally — no symlinks
4. Skip iTerm2 profiles gracefully if iTerm2 isn't installed

### What gets captured

| File | When included |
|------|--------------|
| `~/.zshrc` | Always |
| `~/.p10k.zsh` | p10k profiles |
| `~/oh-my-posh/<theme>.omp.json` | oh-my-posh profiles |
| `~/Library/…/iTerm2/DynamicProfiles/*.json` | When iTerm2 is installed |

---

## Keyboard-First Workflow

Everything here is about keeping your hands on the keyboard. It builds on tmux, zsh and Neovim, adds nothing you have to use, and removes nothing you already know — every older shortcut still works.

### Turning it on

```bash
./setup/tmux-config.sh          # links the session picker and command box, loads the new tmux keys
./role.sh apply keys      # shell pickers and editor defaults
```

Then open a new iTerm2 tab so the Option-key change takes effect (see the iTerm2 section if you installed your profile earlier).

### The direction keys: h j k l

One convention is used everywhere — the four keys under your right hand:

```
h = left    j = down    k = up    l = right
```

Hold the **left Option (⌥)** key and tap a direction to move focus:

```
┌──────────────┬──────────────┐
│ nvim split A │ nvim split B │   ⌥l from A  →  B
│              │              │   ⌥l from B  →  the shell pane (leaves nvim)
├──────────────┴──────┬───────┤   ⌥j from A  →  the pane below
│ zsh                 │ logs  │   ⌥h from logs → zsh
└─────────────────────┴───────┘
```

It makes no difference whether the neighbour is a Neovim split or a tmux pane — the same key crosses both.

> **Left Option only.** The right Option key is left alone so it keeps typing symbols and accented characters on every keyboard layout. Caps Lock is not remapped either.

### Daily moves

| I want to… | Keys |
|---|---|
| Move to the pane or split next door | left `⌥` + `h/j/k/l` |
| Make this pane bigger or smaller | `Ctrl+a`, then `H` `J` `K` or `L` — keep tapping |
| Jump to another project | `t` in the shell, or `Ctrl+a f` in tmux |
| Grab a path, hash or URL that's on screen | `Ctrl+a [`, `?` to search for it, `v` to select, `y` to copy |
| Check git without leaving what I'm doing | `Ctrl+a g` (lazygit popup, `q` to close) |
| Get a shell in a container | `dex` |
| Watch a container's logs | `dlog` |
| Install something with Homebrew | `bi`, start typing its name |
| Stop a runaway process | `fkill` |
| Fix a long command properly | `Esc`, then `v` — it opens in nvim |
| Jump to the file tree in nvim | `Space e` |
| Practise with the mouse switched off | `Ctrl+a m` (press again to turn it back on) |

### Jumping between projects

`t` (or `Ctrl+a f`) lists your running tmux sessions first, then the directories you visit most (from zoxide). Pick one:

- a **session** — you switch to it;
- a **directory** — a session named after the folder is created there, or reused if it already exists.

So `t`, typing `dot`, `Enter` takes you to a `dotfiles` session from anywhere, with its windows and panes as you left them. Two folders with the same name share one session; rename a session with `Ctrl+a $` if you need both.

### If something doesn't respond

| Symptom | Fix |
|---|---|
| `⌥h` types `˙` instead of moving | The iTerm2 profile isn't sending Option as Esc+. See iTerm2 → Option keys. Until then `Ctrl+a h/j/k/l` still works. |
| `t` says the sessionizer is missing | Run `./setup/tmux-config.sh` once. |
| A picker says `keys: fzf not found` | Run `./setup/tools-config.sh`. |

### Turning it off

```bash
./role.sh remove keys     # removes the shell part cleanly
```

The tmux and Neovim keys are additions only; ignore them and nothing else changes. To switch the left Option key back, see iTerm2 → Option keys.

---

## Quick Reference Card

| Task | Command |
|------|---------|
| New Mac setup | `curl -fsSL <bootstrap-url> \| bash` |
| Apply macOS system defaults | `./setup/macos-defaults.sh` |
| Check setup health | `./doctor.sh` |
| Switch shell profile | `./choose-profile.sh` |
| Apply a role | `./role.sh apply work` |
| Remove a role | `./role.sh remove work` |
| Share your config | `./scripts/profile.sh export -o mine.profile.sh` |
| Install someone's container | `./scripts/profile.sh import their-setup.profile.sh` |
| Jump to a recent directory | `z <partial-name>` |
| Find a past command | `Ctrl-R` (atuin) |
| Find a file | `Ctrl-T` or `Space ff` (in nvim) |
| Search file contents | `Space fg` (in nvim) |
| Load project env vars | `direnv allow` (once per `.envrc`) |
| Git status | `git st` or `lg` (lazygit) |
| Stage a single hunk | `Space hs` (in nvim) |
| Blame current line | `Space hb` (in nvim) |
| System resources | `top` (btop) or `meminfo` |
| Split terminal | `Ctrl+a \|` or `Ctrl+a -` |
| Run a tmux command | `Ctrl+a :` (centred box) |
| Move between panes / nvim splits | left `⌥` + `h/j/k/l` |
| Resize a pane | `Ctrl+a` then `H/J/K/L` (repeat the letter) |
| Switch project / session | `t`, or `Ctrl+a f` in tmux |
| Copy text off the screen | `Ctrl+a [`, then `?` search, `v` select, `y` copy |
| lazygit without leaving the pane | `Ctrl+a g` |
| Shell into a container | `dex` |
| Follow a container's logs | `dlog` |
| Find and install a package | `bi <name>` |
| Stop a process | `fkill` |
| Edit a long command in nvim | `Esc` then `v` |
| Save tmux session | `Ctrl+a Ctrl+s` |
| Jump to definition | `gd` (in nvim) |
| Rename symbol | `Space rn` (in nvim) |
| See keybindings | Hold `Space` (in nvim) |

---

## TouchID sudo

TouchID authentication for `sudo` in iTerm2 and tmux.

### Setup

```bash
./setup/touchid-sudo.sh
```

Test it in a native terminal window and in a new tmux session:

```bash
sudo echo ok
```

### How it works

`sudo` loads `pam_reattach.so` as root, so the script copies it from Homebrew's folder,
which your user can change, to `/Library/dotfiles/pam/`, which only root can. It checks
that protection before using the copy. You trust Homebrew's file as it is when copied.

- **Set up before this change?** Run `./setup/touchid-sudo.sh` again. `--status` warns
  while `sudo` still loads the Homebrew file.
- **After `brew upgrade` of pam-reattach,** run it again to update the copy. `--status`
  says when the two differ.

It creates `/etc/pam.d/sudo_local` with:
- `pam_reattach.so` (`optional`) — reattaches tmux to the correct bootstrap port
- `pam_tid.so` (`sufficient`) — TouchID auth; falls through to password on failure

Password auth is never blocked. `sudo_local` survives macOS system updates.

### Status

```bash
./setup/touchid-sudo.sh --status
```

### Emergency revert — no sudo needed

If sudo breaks for any reason, a root LaunchDaemon watches for a trigger file:

```bash
touch /tmp/.revert-touchid-sudo
```

This removes `/etc/pam.d/sudo_local` as root via launchd — no sudo, no osascript, no GUI, no Recovery Mode required. Works headlessly, over SSH, inside tmux.

If nothing happens within 30 seconds:

```bash
launchctl kickstart system/com.dotfiles.touchid-sudo-revert
```

Note: `kickstart` requires admin group membership and may prompt for a password in a GUI session. If unavailable (headless/SSH), reboot — the daemon reloads and a fresh `touch /tmp/.revert-touchid-sudo` will trigger it.

### Clean uninstall

```bash
./setup/touchid-sudo.sh --revert
```

Removes `sudo_local`, the copied module and the LaunchDaemon. Requires working sudo.

---

## Dock Configuration

Role-aware Dock layout manager. Saves layouts to `dock/work.txt` and
`dock/personal.txt`, which are yours alone: git ignores them (`dock/example.txt` shows the
format). Automatically applied when running
`role.sh apply`.

### First-time setup — interactive TUI

```bash
./setup/dock-config.sh
```

1. Choose a role (Work / Personal / Both)
2. Use fzf to select apps and spacers (`--- SPACER ---`) in any order
3. Choose Dock position and whether to clear the existing Dock
4. Config is saved and applied immediately

**Note:** fzf returns items in input-list order, not selection order.
To reorder apps, edit the config file directly after the TUI run.

### Apply a saved config

```bash
./setup/dock-config.sh --apply work
./setup/dock-config.sh --apply personal
```

Called automatically by `role.sh apply work` / `role.sh apply personal`.

### Config files

```
dock/work.txt
dock/personal.txt
```

Format — one entry per line:
- App path: `/Applications/Arc.app`
- Spacer:   `---`
- Metadata: `# dock-position: left` / `# dock-clear: yes` / `# dock-autohide: yes` (show the Dock only when the pointer is at its edge; `no` keeps it shown; without the line your setting stays)
- Comments (`#`) and blank lines are ignored

### Preview without changes

```bash
./setup/dock-config.sh --apply work --dry-run
```
