# Dotfiles

Personal configuration for zsh, Git and VS Code on Linux (Mint/Ubuntu), macOS
and WSL2. Originally forked from [Le Wagon's dotfiles](https://github.com/lewagon/dotfiles).

## Directory structure

```
~/.dotfiles/
├── install.sh                  # Idempotent installer (Linux, macOS, WSL2)
├── zshrc, zprofile, aliases    # Shell config + clone-work/clone-personal -> ~/.zshrc, ~/.zprofile, ~/.aliases
├── gitconfig                   # Git aliases/preferences -> ~/.gitconfig (no identity inside)
├── gitconfig-work.example      # Template for ~/.gitconfig-work
├── gitconfig-personal.example  # Template for ~/.gitconfig-personal
├── ssh/config.example          # Work/personal SSH identities (copy by hand)
├── settings.json               # VS Code settings    -> <VS Code user dir>/settings.json
├── keybindings.json            # VS Code keybindings -> <VS Code user dir>/keybindings.json
├── irbrc, rspec                # Optional Ruby tooling -> ~/.irbrc, ~/.rspec
└── .gitignore                  # Keeps profiles, keys and secrets out of Git
```

Repositories are organized by identity:

```
~/code/work/        # professional repos  -> ~/.gitconfig-work
~/code/personal/    # personal repos      -> ~/.gitconfig-personal
```

## Dependencies

Required: `git`, `zsh`, `curl` and [Oh My Zsh](https://ohmyz.sh/).
The installer adds the `zsh-autosuggestions` and `zsh-syntax-highlighting`
plugins itself. It does not install system packages or languages.

Optional, loaded only if present: [nvm](https://github.com/nvm-sh/nvm)
(with automatic `.nvmrc` switching), rbenv, pyenv, VS Code,
[Claude Code](https://docs.anthropic.com/en/docs/claude-code) (`~/.local/bin` is on `PATH`).

## Installation

### Linux (Mint / Ubuntu)

```bash
sudo apt update && sudo apt install -y git zsh curl
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
git clone https://github.com/Adrianaito/dotfiles.git ~/.dotfiles
~/.dotfiles/install.sh
```

### macOS

```bash
xcode-select --install          # provides git
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
git clone https://github.com/Adrianaito/dotfiles.git ~/.dotfiles
~/.dotfiles/install.sh
```

zsh is the default shell on macOS. [Homebrew](https://brew.sh/) is optional;
`zprofile` loads it on Apple Silicon when present.

### WSL2

Inside the WSL distribution, follow the Linux steps. Keep repositories in the
Linux file system (`~/code/...`), not under `/mnt/c`: it is much faster and
the Git profile rules only match `~/code/...`.

VS Code on WSL reads its **user** settings from Windows
(`%APPDATA%\Code\User`), so the installer does not link them. Copy
`settings.json` and `keybindings.json` there, or use VS Code Settings Sync.

### Making zsh the default shell (Linux/WSL)

The Oh My Zsh installer offers this. Otherwise: `chsh -s "$(which zsh)"`, then log out and in.

## What the installer does

- Symlinks the files above into `$HOME`, creating missing directories.
- Moves any existing file in the way to `<file>.backup.<timestamp>`.
  Backups are never overwritten; correct symlinks are left alone; broken
  symlinks are replaced.
- Clones each missing zsh plugin into `~/.oh-my-zsh/custom/plugins`.
- Creates `~/code/work` and `~/code/personal` if they do not exist.
- Offers to create `~/.gitconfig-work` and `~/.gitconfig-personal` if they do
  not exist (never overwrites them).
- Prints a summary and exits with an error code if anything failed.

It never reads or changes `~/.ssh`, and it can be run again at any time.

## Git profiles

`gitconfig` contains no name or email. It sets `user.useConfigOnly = true`, so
Git refuses to commit until an identity is found, and loads one by location:

| Repository location | Profile file            |
|---------------------|-------------------------|
| `~/code/work/`      | `~/.gitconfig-work`     |
| `~/code/personal/`  | `~/.gitconfig-personal` |
| `~/.dotfiles/`      | `~/.gitconfig-personal` |

Create the profiles with the installer prompt, or by hand:

```bash
cp ~/.dotfiles/gitconfig-work.example ~/.gitconfig-work
cp ~/.dotfiles/gitconfig-personal.example ~/.gitconfig-personal
chmod 600 ~/.gitconfig-work ~/.gitconfig-personal
# then edit name and email in each file
```

Check which identity applies in a repository:

```bash
git config --show-origin user.email
```

For a one-off repository outside `~/code`, set a local identity:
`git config user.email "you@example.com"` (stored in that repo's `.git/config`).

## SSH identities

`ssh/config.example` defines host aliases with one key per identity:

```bash
ssh-keygen -t ed25519 -C "work" -f ~/.ssh/id_ed25519_work
ssh-keygen -t ed25519 -C "personal" -f ~/.ssh/id_ed25519_personal
```

Add each `.pub` key to the matching GitHub/GitLab account, merge the parts you
need from `ssh/config.example` into `~/.ssh/config` (`chmod 600 ~/.ssh/config`),
then clone with the alias:

```bash
git clone git@github.com-work:company/repo.git
git clone git@github.com-personal:me/repo.git
ssh -T git@github.com-work        # test the connection
```

On macOS, `ssh-add --apple-use-keychain ~/.ssh/id_ed25519_work` stores the
passphrase in the Keychain. On Linux/WSL, `AddKeysToAgent yes` adds keys to the
running agent on first use.

## Cloning with the right identity

`clone-work` and `clone-personal` (defined in `aliases`) clone into the
matching folder and rewrite the URL to the matching SSH host alias:

```bash
clone-work https://github.com/acme/api
# -> git clone git@github.com-work:acme/api.git ~/code/work/api

clone-personal git@gitlab.com:me/group/sub/site.git
# -> git clone git@gitlab.com-personal:me/group/sub/site.git ~/code/personal/site

clone-work git@github.com:other-org/api.git other-api   # custom folder name
```

They accept GitHub and GitLab URLs in SSH (`git@host:path`, `ssh://git@host/path`)
or HTTPS form, including nested GitLab groups. They refuse to run if the
destination already exists, if the URL is not a plain repository URL (for
example a `/tree/main` browser link), or if the SSH alias is missing from
`~/.ssh/config`.

## How Git identities and SSH keys work together

Two independent things must match: **who you are in commits** (name and email)
and **which account you authenticate as** (SSH key). Both are chosen by folder:

| Repository in      | Commit identity from    | SSH key                       |
|--------------------|-------------------------|-------------------------------|
| `~/code/work/`     | `~/.gitconfig-work`     | `~/.ssh/id_ed25519_work`      |
| `~/code/personal/` | `~/.gitconfig-personal` | `~/.ssh/id_ed25519_personal`  |

1. `gitconfig` includes the profile for the folder (`includeIf "gitdir:..."`).
2. The profile sets `user.name`/`user.email` and
   `core.sshCommand = ssh -i ~/.ssh/id_ed25519_<profile> -o IdentitiesOnly=yes`,
   so every remote of a repo in that folder uses that key, even a plain
   `git@github.com:` URL.
3. The `*-work` / `*-personal` host aliases in `~/.ssh/config` select the same
   key. They make the remote URL itself say which account it uses, and they also
   work outside Git (`ssh -T git@github.com-work`).

Keep the three consistent: a repo in `~/code/work` should have a `-work` remote
(or plain host) and the work key in its profile. If they disagree (for example a
`github.com-personal` remote inside `~/code/work`), SSH may offer both keys and
you can end up authenticated as the wrong account. Check with:

```bash
git config --show-origin user.email      # which profile is active
git config core.sshCommand               # which key Git uses
git remote -v                            # which host alias the remote uses
```

Profiles created by `install.sh` include `core.sshCommand`. For an existing
profile without it, the installer prints a warning and leaves the file alone;
copy the `[core]` block from `gitconfig-<profile>.example`.

## Updating

```bash
cd ~/.dotfiles
git pull
./install.sh      # only needed when new files were added
exec zsh          # reload the shell
```

Edits to linked files (for example `~/.zshrc`) change the repository directly;
commit them from `~/.dotfiles`.

## Troubleshooting

- **`fatal: no email was given and auto-detection is disabled`**: the repo is
  outside `~/code/work` and `~/code/personal`, or the profile file is missing.
  See [Git profiles](#git-profiles).
- **`[oh-my-zsh] plugin 'zsh-autosuggestions' not found`**: run `./install.sh` again.
- **Locale warnings (`setlocale: LC_ALL`)** on Linux: `sudo locale-gen en_US.UTF-8`.
- **Slow shell start**: time it with `time zsh -i -c exit`. nvm is the usual cause.
- **Wrong SSH key used**: check `ssh -vT git@github.com-work` and that the
  remote URL uses the host alias (`git remote -v`).

## Rollback

The installer only creates symlinks and backups. To undo it:

```bash
# Remove a link and restore the backup (pick the timestamp you want)
rm ~/.zshrc
mv ~/.zshrc.backup.<timestamp> ~/.zshrc

# List all backups the installer created
ls -a ~ | grep '\.backup\.'
```

The Git profiles (`~/.gitconfig-work`, `~/.gitconfig-personal`), `~/code/*`
folders and zsh plugins are left in place; delete them by hand if needed.

## Security

`.gitignore` keeps real Git profiles, SSH keys, `.env` files and credentials
out of the repository. Never commit them. Before pushing, check with
`git status` and `git diff --cached`.
