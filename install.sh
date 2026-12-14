#!/usr/bin/env bash
#
# Dotfiles installer for Linux, macOS and WSL2.
#
# Safe to run many times: correct symlinks are left alone, existing files are
# moved to timestamped backups (never overwritten), and nothing is installed
# system-wide. It never touches ~/.ssh and never overwrites Git profiles.
#
# Usage: ~/.dotfiles/install.sh   (works from any directory)

set -u

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
ERROR_COUNT=0
ERROR_LIST=""

info()  { printf -- '-----> %s\n' "$*"; }
warn()  { printf -- '[warn] %s\n' "$*" >&2; }
error() {
  printf -- '[error] %s\n' "$*" >&2
  ERROR_COUNT=$((ERROR_COUNT + 1))
  ERROR_LIST="$ERROR_LIST  - $*
"
}

# --- Platform detection -----------------------------------------------------
detect_os() {
  case "$(uname -s)" in
    Darwin) echo macos ;;
    Linux)
      if [ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/version 2> /dev/null; then
        echo wsl
      else
        echo linux
      fi ;;
    *) echo unknown ;;
  esac
}
OS="$(detect_os)"

# --- Helpers ----------------------------------------------------------------

# Move a file, directory or wrong symlink out of the way, to a backup name
# that never overwrites a previous backup.
backup() {
  local target="$1" dest="$1.backup.$TIMESTAMP" n=1
  while [ -e "$dest" ] || [ -L "$dest" ]; do
    dest="$1.backup.$TIMESTAMP.$n"; n=$((n + 1))
  done
  if mv "$target" "$dest"; then
    info "Backed up $target to $dest"
  else
    error "Could not back up $target"; return 1
  fi
}

# Symlink $1 (file in this repo) to $2, creating parent directories.
link() {
  local source="$1" target="$2"
  if [ ! -e "$source" ]; then
    error "Missing source file $source"; return 1
  fi
  if [ -L "$target" ] && [ "$(readlink "$target")" = "$source" ]; then
    return 0 # already correct
  fi
  mkdir -p "$(dirname "$target")" || { error "Could not create $(dirname "$target")"; return 1; }
  if [ -L "$target" ] && [ ! -e "$target" ]; then
    info "Replacing broken symlink $target"
    rm "$target" || { error "Could not remove broken symlink $target"; return 1; }
  elif [ -e "$target" ] || [ -L "$target" ]; then
    backup "$target" || return 1
  fi
  if ln -s "$source" "$target"; then
    info "Linked $target -> $source"
  else
    error "Could not link $target"
  fi
}

# Clone an Oh My Zsh plugin if it is not there yet.
install_zsh_plugin() {
  local name="$1" url="$2" dir="$ZSH_CUSTOM_DIR/plugins/$1"
  if [ -d "$dir" ]; then
    return 0
  fi
  info "Installing zsh plugin $name"
  git clone --depth 1 --quiet "$url" "$dir" || error "Could not clone $name from $url"
}

# Create ~/.gitconfig-<profile> after asking, only if it does not exist.
setup_git_profile() {
  local profile="$1" file="$HOME/.gitconfig-$1" answer name email
  if [ -e "$file" ]; then
    info "Git profile $file already exists (left unchanged)"
    if ! git config -f "$file" core.sshCommand > /dev/null 2>&1; then
      warn "$file has no core.sshCommand; see $DOTFILES_DIR/gitconfig-$profile.example"
    fi
    return 0
  fi
  if [ ! -t 0 ]; then
    warn "No $file yet. Copy $DOTFILES_DIR/gitconfig-$profile.example to set it up."
    return 0
  fi
  printf 'Create the %s Git profile (%s) now? [y/N] ' "$profile" "$file"
  read -r answer
  case "$answer" in [yY]*) ;; *) warn "Skipped $profile Git profile"; return 0 ;; esac
  printf '  Name: ';  read -r name
  printf '  Email: '; read -r email
  if [ -z "$name" ] || [ -z "$email" ]; then
    warn "Name or email empty: skipped $profile Git profile"; return 0
  fi
  if (umask 077 && printf '[user]\n  name = %s\n  email = %s\n[core]\n  sshCommand = ssh -i ~/.ssh/id_ed25519_%s -o IdentitiesOnly=yes\n' "$name" "$email" "$profile" > "$file"); then
    info "Created $file"
  else
    error "Could not write $file"
  fi
}

# --- Checks -----------------------------------------------------------------
info "Dotfiles: $DOTFILES_DIR (platform: $OS)"
[ "$OS" = unknown ] && warn "Unrecognized platform $(uname -s); continuing with Linux defaults"
command -v git > /dev/null || error "git is not installed"
command -v zsh > /dev/null || warn "zsh is not installed (see README)"

# --- Shell and tool configuration -------------------------------------------
for name in aliases gitconfig irbrc rspec zprofile zshrc; do
  link "$DOTFILES_DIR/$name" "$HOME/.$name"
done

# --- Oh My Zsh plugins --------------------------------------------------------
if [ -d "$HOME/.oh-my-zsh" ]; then
  ZSH_CUSTOM_DIR="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
  mkdir -p "$ZSH_CUSTOM_DIR/plugins" || error "Could not create $ZSH_CUSTOM_DIR/plugins"
  if command -v git > /dev/null; then
    install_zsh_plugin zsh-autosuggestions https://github.com/zsh-users/zsh-autosuggestions
    install_zsh_plugin zsh-syntax-highlighting https://github.com/zsh-users/zsh-syntax-highlighting
  fi
else
  warn "Oh My Zsh not found in ~/.oh-my-zsh: install it, then run this script again (see README)"
fi

# --- VS Code ------------------------------------------------------------------
case "$OS" in
  macos) CODE_USER_DIR="$HOME/Library/Application Support/Code/User" ;;
  wsl)   CODE_USER_DIR="" ;;
  *)     CODE_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/Code/User" ;;
esac
if [ -n "$CODE_USER_DIR" ]; then
  for name in settings.json keybindings.json; do
    link "$DOTFILES_DIR/$name" "$CODE_USER_DIR/$name"
  done
else
  warn "WSL: VS Code settings live on the Windows side and were not linked (see README)"
fi

# --- Code folders and Git profiles --------------------------------------------
for dir in "$HOME/code/work" "$HOME/code/personal"; do
  if [ ! -d "$dir" ]; then
    mkdir -p "$dir" && info "Created $dir" || error "Could not create $dir"
  fi
done
setup_git_profile work
setup_git_profile personal

# --- Summary -----------------------------------------------------------------
echo
if [ "$ERROR_COUNT" -gt 0 ]; then
  echo "Finished with $ERROR_COUNT error(s):"
  printf '%s' "$ERROR_LIST"
  exit 1
fi
echo "👌 Done. Open a new terminal (or run 'exec zsh') to load the configuration."
echo "   SSH is not configured automatically: see $DOTFILES_DIR/ssh/config.example"
