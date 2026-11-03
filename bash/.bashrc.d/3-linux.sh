# Only run on standard (non-Nix, non-NAS) Linux
[ -z "$IS_LINUX" ] && return
[ -n "$IS_NIXOS" ] && return
[ -n "$IS_NAS" ] && return

alias tdr="agyh ~/Godot/drag-race"

alias kitty_config="vim /home/amcolash/Github/dotfiles/kitty/.config/kitty/kitty.conf"

kitty_update() {
  # download/update version
  curl -L https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin

  # Create symbolic links to add kitty and kitten to PATH (assuming ~/.local/bin is in your system-wide PATH)
  ln -sf ~/.local/kitty.app/bin/kitty ~/.local/kitty.app/bin/kitten ~/.local/bin/
  # Place the kitty.desktop file somewhere it can be found by the OS
  cp ~/.local/kitty.app/share/applications/kitty.desktop ~/.local/share/applications/
  # If you want to open text files and images in kitty via your file manager also add the kitty-open.desktop file
  cp ~/.local/kitty.app/share/applications/kitty-open.desktop ~/.local/share/applications/
  # Update the paths to the kitty and its icon in the kitty desktop file(s)
  sed -i "s|Icon=kitty|Icon=$(readlink -f ~)/.local/kitty.app/share/icons/hicolor/256x256/apps/kitty.png|g" ~/.local/share/applications/kitty*.desktop
  sed -i "s|Exec=kitty|Exec=$(readlink -f ~)/.local/kitty.app/bin/kitty|g" ~/.local/share/applications/kitty*.desktop
  # Make xdg-terminal-exec (and hence desktop environments that support it use kitty)
  echo 'kitty.desktop' >~/.config/xdg-terminals.list
}

# Mostly ChatGPT for this helper function
stow_file() {
  local stow_package="$1"
  local target_file="$2"

  if [ -z "$stow_package" ] || [ -z "$target_file" ]; then
    echo "Usage: stow_file <package_name> <target_file>"
    echo "  Example: stow_file system /etc/default/limine"
    return 1
  fi

  local stow_bin
  stow_bin="$(command -v stow)"
  if [ -z "$stow_bin" ]; then
    stow_bin="/home/linuxbrew/.linuxbrew/bin/stow"
  fi

  if [ ! -x "$stow_bin" ]; then
    echo "Error: stow binary not found."
    return 1
  fi

  local dotfiles_root="${DOTFILES:-$HOME/Github/dotfiles}"

  # Resolve absolute path
  local abs_file
  abs_file="$(realpath -m "$target_file")"

  if [ ! -f "$abs_file" ]; then
    echo "Error: Target file not found: $abs_file"
    return 1
  fi

  # Strip leading slash to build a clean relative path inside the package
  local rel_path="${abs_file#/}"
  local dest_path="$dotfiles_root/$stow_package/$rel_path"
  local dest_dir="$(dirname "$dest_path")"

  echo "Preparing destination: $dest_dir"
  mkdir -p "$dest_dir" || {
    echo "Error creating directory $dest_dir"
    return 1
  }

  echo "Moving '$abs_file' to '$dest_path'..."
  sudo mv "$abs_file" "$dest_path" || {
    echo "Error moving file"
    return 1
  }

  # Fix ownership so git operations work without sudo
  sudo chown -R "$(id -un):$(id -gn)" "$dotfiles_root/$stow_package"

  echo "Restoring symlink via GNU Stow targeting '/'..."
  sudo "$stow_bin" -d "$dotfiles_root" -t / "$stow_package" || {
    echo "Error: Stow symlinking failed"
    return 1
  }

  echo "Successfully stowed: $abs_file -> $(readlink -f "$abs_file")"
}
