# Setting up a new Mac

This checklist covers what cloning the repo does not give you. Work through it in order.
The old Mac stays untouched. For the short runbook, including what the installer asks,
see [bootstrap.md](bootstrap.md).

## Before bootstrap

### 1. Command Line Tools

Install the Command Line Tools for Xcode 27 first:

```bash
xcode-select --install
```

### 2. Get the repo

Clone it first. Create a new SSH key on the new Mac:

```bash
ssh-keygen -t ed25519
cat ~/.ssh/id_ed25519.pub
```

Add that public key at <https://github.com/settings/keys>, then clone into
`~/code/dotfiles`, the folder `bootstrap.sh` expects:

```bash
mkdir -p ~/code
git clone git@github.com:V01DL1NG/dotfiles.git ~/code/dotfiles
cd ~/code/dotfiles
```

`bootstrap.sh` runs `git pull` in that folder, which uses the same SSH access.

The repo is public, so it needs no key to clone: use its HTTPS address instead.

### 3. Optional: your own Git settings file

If you want to keep the old Git settings, copy the repo's `config/gitconfig` from the old Mac into
`~/code/dotfiles/config/gitconfig` now. Do the same with `config/ssh_config` for your SSH
hosts; the SSH step in bootstrap writes that file again, so keep your own copy to compare. If the old Mac's repo has no `config/` folder yet,
the file is `gitconfig` at the top of the repo. The setup creates it from `config/gitconfig.template`
only when it is missing. Check it for tokens and for paths that only exist on the old Mac.

### 4. Preview the macOS settings

`bootstrap.sh` applies the `minimal` macOS preset by itself, so look at it first:

```bash
./setup/macos-defaults.sh minimal --dry-run
```

These settings have not been verified on macOS 27. If something looks wrong, do not run
`bootstrap.sh` until you have changed or removed it in `macos-defaults.sh`. To choose more
settings afterwards, run `./setup/macos-defaults.sh`.

## Install

### 5. Run bootstrap

```bash
bash bootstrap.sh
```

It installs Homebrew, applies the preset and runs the full install, which asks for a
theme, about SSH, whether to set up Spotify (say no until the app is installed) and about
tmux. The SSH step backs up an existing `~/.ssh/config` before linking the repo's one.

Open a **new terminal** afterwards. The profile puts Homebrew on `PATH`.

### 6. Install everything in the Brewfile

```bash
cd ~/code/dotfiles
brew bundle install --file=Brewfile
```

Some apps ask for approval in System Settings. Open Neovim after this step: its language
servers need `node`, which the Brewfile installs. Warnings about missing `npm` during
bootstrap are expected.

Then apply your theme again, with your colours and style (see `./scripts/profile.sh list`):

```bash
./choose-profile.sh velvet slabs
```

Bootstrap runs before iTerm2 and kitty are installed, so it can skip their profile files.
This adds them.

### 7. Claude Code

Claude Code is not in the Brewfile. Install it with the
[native installer](https://code.claude.com/docs/en/setup):

```bash
curl -fsSL https://claude.ai/install.sh | bash
```

It puts `claude` in `~/.local/bin`. If the command is not found, add this line to
`~/.zshrc_local` and open a new terminal:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Then set up Spotify search and library, if you use them. Open the Spotify app and sign in first.
It needs Spotify Premium:

```bash
./setup/spotify-config.sh
```

## Bring over by hand

### 8. Local files

All of these are optional and none of them is in the repo. Copy the ones you use, and check
each for passwords, tokens and old paths. If the old Mac's repo has no `config/` folder yet,
`statusline-config.json` is at the top of the repo there; put it in `config/` on the new Mac.

| File | What it holds |
|---|---|
| `~/.zshrc_local` | your own shell lines |
| `~/.zprofile` | login shell settings; merge into an existing file, do not overwrite it |
| `~/.tmux.conf.local` | your tmux settings |
| `~/.tmux.conf.plugins` | your tmux plugins |
| `~/.config/ff/` | your `ff` profiles |
| `~/.config/spotify-player/app.toml` | `spotify_player` settings; not the saved sign-ins |
| `config/ssh_config` (in the repo folder) | your SSH hosts; see step 3 |
| `config/statusline-config.json` (in the repo folder) | status line customisation |
| `~/.secrets/` | encrypted secret files read by `roles/secrets.zsh`; copy privately |

The repo's `config/gitconfig` is covered in step 3. If you did not copy it, set your identity:

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

### 9. Personal shell lines

The profile replaces `~/.zshrc`, and `update.sh` manages it. Compare the old Mac's `~/.zshrc`
with the one the profile installed and move your own lines (aliases, functions, `PATH` entries)
into `~/.zshrc_local`, which every profile loads last. If you copied that file in step 8,
add to it rather than replacing it. Leave out the old `ff` and `fastfetch` lines; setup
adds its own.

Do not copy role blocks. Apply each role you use again from the repo folder:

```bash
./role.sh apply work      # or personal, server
```

### 10. Shell history (Atuin)

Atuin history does not travel through this repo, and **must never be committed**. Pick one:

- **Start fresh** (default). Nothing to do.
- **Atuin sync.** On the old Mac run `atuin register` (or `atuin login`), then
  `atuin sync`, and note the key from `atuin key`. On the new Mac run `atuin login` with
  that key, then `atuin sync`. Keep the key private.
- **Copy the database.** Close every shell that uses Atuin on both Macs, then copy
  `~/.local/share/atuin/history.db`, with `history.db-wal` and `history.db-shm` if they
  exist, over a private channel such as AirDrop.

### 11. SSH keys

The new key from step 2 is the normal path. Nothing moves your old keys automatically.

If you need some old keys, you can export them yourself. Keys stored in 1Password are not
covered.

On the **old** Mac, update the repo so it has the script:

```bash
cd ~/code/dotfiles
git pull
```

If that Mac was set up before the repo had folders, also run `./update.sh` there. Until
then tmux and Neovim do not load their config.

Then name each key you want. The matching `.pub` file is included:

```bash
./scripts/ssh-export.sh -o ~/ssh-keys.tar.gpg KEY_NAME
```

Do not write the file to a folder that syncs to a cloud service. Desktop and Documents may
sync to iCloud.

It asks for a passphrase and writes one encrypted file. It refuses to overwrite a file or
to write inside a Git repository. Run it without arguments to see your key names.

Move the file by hand, with AirDrop or a USB drive. On the **new** Mac, unpack it into a
new, empty folder, so nothing replaces your new key:

```bash
mkdir -m 700 ~/ssh-import
gpg -d ~/Downloads/ssh-keys.tar.gpg | tar -xf - -C ~/ssh-import
mkdir -p ~/.ssh
chmod 700 ~/.ssh
mv -n ~/ssh-import/* ~/.ssh/
ls -A ~/ssh-import
```

`mv -n` does not overwrite. Anything `ls` still shows has a name that already exists in
`~/.ssh`; rename it and move it yourself. Then set permissions, naming each moved key:

```bash
chmod 600 ~/.ssh/KEY_NAME
chmod 644 ~/.ssh/KEY_NAME.pub
```

When the keys work, delete `~/ssh-import` and every copy of the encrypted file.

## Finish

### 12. Sign in to GitHub CLI

```bash
gh auth login
```

### 13. Check the setup

```bash
~/code/dotfiles/doctor.sh
```

In iTerm2, set the **Dotfiles** profile as the default.
