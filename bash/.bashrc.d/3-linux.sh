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

# Helper function to adopt and stow files into dotfiles
stow_file() {
  local stow_package=""
  local target_file=""

  # Handle flexible arguments:
  # 1 arg: stow_file /etc/default/limine (auto-infers 'system' package for files outside $HOME)
  # 2 args: stow_file <package_name> <target_file>
  # 2 args (swapped): stow_file <target_file> <package_name>
  if [ $# -eq 1 ]; then
    local arg_path="${1/#\~/$HOME}"
    arg_path="$(realpath -s -m "$arg_path")"
    if [[ "$arg_path" != "$HOME"* ]]; then
      stow_package="system"
      target_file="$1"
    else
      echo "Error: For files inside your home directory, please specify the package name." >&2
      echo "Usage: stow_file <package_name> <target_file>" >&2
      echo "  Example: stow_file kde ~/.config/kwinrc" >&2
      return 1
    fi
  elif [ $# -eq 2 ]; then
    # Detect if arguments were passed in reverse order (e.g. stow_file /etc/default/limine system)
    if [[ "$1" == "/"* || "$1" == "~"* ]] && [[ "$2" != "/"* && "$2" != "~"* ]]; then
      target_file="$1"
      stow_package="$2"
    else
      stow_package="$1"
      target_file="$2"
    fi
  else
    echo "Usage: stow_file [package_name] <target_file>"
    echo "  Example: stow_file kde ~/.config/kwinrc"
    echo "  Example: stow_file system /etc/default/limine"
    echo "  Example: stow_file /etc/default/limine"
    return 1
  fi

  # Expand leading ~ if target_file was quoted
  target_file="${target_file/#\~/$HOME}"

  # If package is explicitly "system" and target doesn't start with /, assume root /
  if [ "$stow_package" = "system" ] && [[ "$target_file" != /* ]]; then
    target_file="/$target_file"
  fi

  # Resolve absolute path without dereferencing symlinks
  local abs_file
  abs_file="$(realpath -s -m "$target_file")"

  local dotfiles_root="${DOTFILES:-$HOME/Github/dotfiles}"

  # Determine stow target and relative path based on location / package
  local stow_target
  local rel_path
  local is_system=false

  if [[ "$stow_package" == "system" || "$abs_file" != "$HOME"* ]]; then
    is_system=true
    stow_package="system"
    stow_target="/"
    # Strip leading / for system-level files
    rel_path="${abs_file#/}"
  else
    stow_target="$HOME"
    # Strip $HOME/ from the beginning of the path
    rel_path="${abs_file#"$HOME"/}"
  fi

  local dest_path="$dotfiles_root/$stow_package/$rel_path"
  local dest_dir
  dest_dir="$(dirname "$dest_path")"
  local target_dir
  target_dir="$(dirname "$abs_file")"

  # 1. Check if the target is already stowed to this exact dotfiles location
  if [ -L "$abs_file" ]; then
    local current_target
    current_target="$(readlink -f "$abs_file" 2>/dev/null || true)"
    local real_dest
    real_dest="$(realpath -m "$dest_path" 2>/dev/null || true)"
    if [ -n "$current_target" ] && [ "$current_target" = "$real_dest" ]; then
      echo "Already stowed: $abs_file -> $dest_path"
      return 0
    fi
  fi

  # 2. Verify existence: either the file exists on the system, or it already exists in dotfiles
  if [ ! -e "$abs_file" ] && [ ! -L "$abs_file" ]; then
    if [ -f "$dest_path" ]; then
      echo "Notice: File exists in dotfiles ($dest_path) but not linked on system. Proceeding to link..."
    else
      echo "Error: Target file not found: $abs_file" >&2
      return 1
    fi
  fi

  # 3. Check sudo requirements
  local mv_sudo=""
  if [ -e "$abs_file" ] || [ -L "$abs_file" ]; then
    if [ ! -w "$abs_file" ] || [ ! -w "$target_dir" ]; then
      mv_sudo="sudo"
    fi
  fi

  # 4. Move file to dotfiles if it exists on the system as regular file / unlinked
  if [ -e "$abs_file" ] || [ -L "$abs_file" ]; then
    echo "Preparing destination: $dest_dir"
    mkdir -p "$dest_dir" || {
      echo "Error creating directory $dest_dir" >&2
      return 1
    }

    echo "Moving '$abs_file' to '$dest_path'..."
    $mv_sudo mv -f "$abs_file" "$dest_path" || {
      echo "Error moving file" >&2
      return 1
    }

    # Fix ownership in dotfiles so git works without sudo
    if [ -n "$mv_sudo" ]; then
      sudo chown -R "$(id -un):$(id -gn)" "$dest_dir"
    fi
  fi

  # 5. Restore/create symlink
  if [ "$is_system" = true ]; then
    # System files: Direct symlink (GNU Stow should NOT manage root /)
    echo "Creating system symlink: $abs_file -> $dest_path..."
    if [ ! -d "$target_dir" ]; then
      sudo mkdir -p "$target_dir"
    fi

    sudo ln -sf "$dest_path" "$abs_file" || {
      echo "Error: Failed to create system symlink: $abs_file" >&2
      return 1
    }

    # Automatically reload affected system services if applicable
    if [[ "$rel_path" == *"systemd"* ]]; then
      echo "Reloading systemd daemons..."
      sudo systemctl daemon-reload 2>/dev/null || true
      systemctl --user daemon-reload 2>/dev/null || true
    fi
    if [[ "$rel_path" == *"udev"* ]]; then
      echo "Reloading udev rules..."
      sudo udevadm control --reload-rules 2>/dev/null || true
      sudo udevadm trigger 2>/dev/null || true
    fi
    if [[ "$rel_path" == *"sysctl"* ]]; then
      echo "Applying sysctl settings..."
      sudo sysctl --system 2>/dev/null || true
    fi
  else
    # Normal files: GNU Stow targeting $HOME
    local stow_bin
    stow_bin="$(command -v stow)"
    if [ -z "$stow_bin" ]; then
      stow_bin="/home/linuxbrew/.linuxbrew/bin/stow"
    fi
    if [ ! -x "$stow_bin" ]; then
      echo "Error: stow binary not found." >&2
      return 1
    fi

    local stow_sudo=""
    if [ ! -w "$target_dir" ]; then
      stow_sudo="sudo"
    fi

    echo "Restoring symlink via GNU Stow targeting '$stow_target'..."
    $stow_sudo "$stow_bin" -d "$dotfiles_root" -t "$stow_target" "$stow_package" || {
      echo "Error: Stow symlinking failed" >&2
      return 1
    }
  fi

  echo "Successfully stowed: $abs_file -> $(readlink -f "$abs_file")"
}
