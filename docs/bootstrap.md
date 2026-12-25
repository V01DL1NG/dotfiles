# Bootstrap a fresh Mac

A runbook from an empty macOS to the Street Punk setup with `ff` and the Spotify
dashboard. What to carry over from an old Mac is in [migration.md](migration.md).

> **Not yet run on a clean macOS.** The steps come from reading the scripts. The test suite
> passes on a Mac that was already set up, which does not prove this. Keep the old Mac
> as it is until the new one works. A virtual machine is a good place to try first.

## 0. On the old Mac, first

- [ ] Everything you want is pushed. Check `git status` and `git branch -vv`.
- [ ] Copy what is not in the repo (see [the table below](#not-in-the-repo)).

## 1. Command Line Tools

```bash
xcode-select --install
```

Wait for it to finish.

## 2. SSH key and clone

Clone first, so you can read what runs.

```bash
ssh-keygen -t ed25519          # keep the suggested path, ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub      # add it at https://github.com/settings/keys
mkdir -p ~/code
git clone git@github.com:V01DL1NG/dotfiles.git ~/code/dotfiles
cd ~/code/dotfiles
```

Use exactly `~/code/dotfiles`: `bootstrap.sh` expects it.

If you keep your old Git settings or SSH hosts, copy `config/gitconfig` and
`config/ssh_config` from the old Mac's repo into `config/` now. Neither is in Git. Check
them for tokens and old paths.

## 3. Look at the macOS settings

Bootstrap applies the `minimal` preset without asking:

```bash
./setup/macos-defaults.sh minimal --dry-run
```

These settings have not been verified on macOS 27. If something looks wrong, change it in
`setup/macos-defaults.sh` before you go on.

## 4. Run bootstrap

```bash
bash bootstrap.sh
```

It installs Homebrew, applies the preset and runs `install-all.sh`. It asks you things:

| Question | Answer |
|---|---|
| colours, then style | `streetpunk`, then `matrix` |
| SSH setup menus | Choose a method that uses **file-based keys** ("File-based keys only", or the 1Password one with the file fallback). "1Password agent only" would not use the key from step 2. You already have a key, so you do not need another. |
| Add the media player, mmm? | **Yes** (Enter). It needs the GitHub sign-in, because its repository is private. |
| Set up Spotify search and library? | **No** for now. The Spotify app is not installed yet (step 7). |
| Customise tmux settings? | `n` keeps the base config |

Then **open a new terminal** and check that GitHub still works, because the SSH step has
replaced `~/.ssh/config` (an existing one is backed up):

```bash
cd ~/code/dotfiles && git pull
```

Some symbols look wrong until step 5 installs the Nerd Font.

## 5. Install the apps

Bootstrap does **not** install the Brewfile. Pick one:

```bash
# only what this look and Spotify need
brew install --cask iterm2 font-fira-code-nerd-font spotify rectangle
```

```bash
# or everything. Read the Brewfile first: it is large, with security tools,
# virtualisation and Docker. Some apps ask for approval in System Settings.
brew bundle install --file=Brewfile
```

With the short list, Neovim's language servers still need Node: `brew install node`.

## 6. Apply the theme again

iTerm2 and kitty were not there during bootstrap, so their profile files may be missing.

```bash
./choose-profile.sh streetpunk matrix
```

In iTerm2, set the **Dotfiles** profile as the default, and continue in iTerm2.

## 7. Spotify (needs Premium)

1. Open the Spotify app, sign in and play something on this Mac.
2. Run the setup. It installs `spotify_player` and `jq` if needed,
   then asks before signing in. Read what access it asks for.

   ```bash
   ./setup/spotify-config.sh
   ./setup/spotify-config.sh --status    # everything should say yes
   ```

3. In the browser, a second page may say `redirect_uri: Not matching configuration`.
   That is expected with `spotify_player` 0.25.2: close the tab.
4. The sign-in opens `spotify_player` once. Press `q` when it appears. If it stays blank,
   press a key; if it fails with `cursor position could not be read`, run the setup again.
5. When macOS asks to let your terminal control Spotify, allow it.

In tmux: `Ctrl+a P` opens `mmm`. Your library can take a moment to load the first time. If
you skipped the player earlier, add it with `./update.sh add player`.

## 8. Window shortcuts (optional)

```bash
./setup/rectangle-config.sh
```

## 9. Check

```bash
./doctor.sh
ff
```

- [ ] `doctor.sh` shows no failures; read its warnings
- [ ] the prompt and tmux are red and cyan, the cursor is a blinking yellow block
- [ ] `ff` shows the art and the system info
- [ ] `Ctrl+a P` opens `mmm`, and `mmm doctor` reports no problems
- [ ] starting a track there plays it, and Spotify stays in the background
- [ ] `gh auth login` is done

`mmm` has been tried in a simulated clean setup, not yet on a new Mac. If it fails to start,
note the error and the output of `mmm doctor`.

## Not in the repo

| What | Where | Note |
|---|---|---|
| your shell lines | `~/.zshrc_local` | leave out the `ff` and `fastfetch` lines; setup adds them |
| your `ff` profiles | `~/.config/ff/` | |
| player settings | `~/.config/spotify-player/app.toml` | check it before copying |
| Git settings, SSH hosts | `config/gitconfig`, `config/ssh_config` | step 2 |
| shell roles | | apply again: `./role.sh apply <role>`; some need their own external tools |
| SSH keys, Atuin history, secrets | | see [migration.md](migration.md); never commit them |
| unpushed branches | | push them from the old Mac |

Sign in again to Spotify and the GitHub CLI. Do not copy their saved sign-ins. The
player's "Recent" starts empty.

If you did not copy `config/gitconfig`, set your identity:

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```
