#!/usr/bin/env bash
#
# scripts/stow_system.sh
# Interactive and selective stowing of system files from dotfiles/system to live root (/).
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SYSTEM_DIR="$DOTFILES_ROOT/system"

GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS] [FILE_PATTERNS...]

Stow system files from dotfiles/system into the live system root (/).
By default, launches an interactive menu to choose which files to stow.

Options:
  -e, --existing   Stow all files that currently exist on the system (non-interactive)
  -a, --all        Stow all files in system/ (non-interactive)
  -h, --help       Show this help message

Arguments:
  FILE_PATTERNS    Stow only files matching the given pattern(s) (e.g. 'udev', 'sleep.conf')

Examples:
  $(basename "$0")                   # Open interactive checklist menu
  $(basename "$0") --existing        # Stow all files that exist on the system
  $(basename "$0") udev              # Stow all udev rules
  $(basename "$0") etc/systemd/sleep.conf
EOF
}

is_file_stowed() {
  local rel_path="$1"
  local target_path="/$rel_path"
  local repo_path="$SYSTEM_DIR/$rel_path"

  if [ -L "$target_path" ]; then
    local link_target
    link_target="$(readlink -f "$target_path" 2>/dev/null || true)"
    local real_repo
    real_repo="$(readlink -f "$repo_path" 2>/dev/null || true)"
    if [ -n "$link_target" ] && [ "$link_target" = "$real_repo" ]; then
      return 0
    fi
  fi
  return 1
}

stow_file() {
  local rel_path="$1"
  local target_path="/$rel_path"
  local repo_path="$SYSTEM_DIR/$rel_path"

  if [ ! -f "$repo_path" ]; then
    echo -e "  ${RED}[!] File not found in dotfiles:${NC} $rel_path"
    return 1
  fi

  # If already stowed, nothing to do
  if is_file_stowed "$rel_path"; then
    echo -e "  ${CYAN}[=] Already stowed:${NC} $target_path"
    return 0
  fi

  # If target file exists on system as regular file / different symlink
  if [ -e "$target_path" ] || [ -L "$target_path" ]; then
    # If content differs, overwrite repo with live system version
    if [ -f "$target_path" ] && ! cmp -s "$repo_path" "$target_path" 2>/dev/null; then
      if [ -r "$target_path" ]; then
        cp "$target_path" "$repo_path"
      else
        sudo cp "$target_path" "$repo_path"
        sudo chown "$(id -u):$(id -g)" "$repo_path"
      fi
      echo -e "  ${YELLOW}[+] Updated repo with system version:${NC} $rel_path"
    fi

    # Remove existing target
    sudo rm -f "$target_path"
  else
    # Create parent directory if needed
    local target_dir
    target_dir="$(dirname "$target_path")"
    if [ ! -d "$target_dir" ]; then
      sudo mkdir -p "$target_dir"
    fi
  fi

  # Create symlink
  sudo ln -s "$repo_path" "$target_path"
  echo -e "  ${GREEN}[✓] Stowed:${NC} $target_path -> $repo_path"
}

unstow_file() {
  local rel_path="$1"
  local target_path="/$rel_path"

  if is_file_stowed "$rel_path"; then
    sudo rm -f "$target_path"
    echo -e "  ${RED}[X] Unstowed:${NC} $target_path"
  fi
}

post_stow_services() {
  echo
  echo "[+] Reloading system services and configurations..."

  # Reload systemd daemons if systemd files exist
  sudo systemctl daemon-reload 2>/dev/null || true
  systemctl --user daemon-reload 2>/dev/null || true

  # Keylightc
  if [ -L "/usr/lib/systemd/system/keylightc.service" ]; then
    if command -v keylightc >/dev/null 2>&1; then
      sudo systemctl --system enable --now keylightc 2>/dev/null || true
      echo "  [✓] Enabled keylightc.service"
    else
      echo "  [!] keylightc binary not found, skipping service enable"
    fi
  fi

  # Flatpak timers
  if [ -L "/etc/systemd/system/update-system-flatpaks.timer" ]; then
    sudo systemctl --system enable --now update-system-flatpaks.timer 2>/dev/null || true
    echo "  [✓] Enabled update-system-flatpaks.timer"
  fi

  if [ -L "/etc/systemd/user/update-user-flatpaks.timer" ]; then
    systemctl --user enable --now update-user-flatpaks.timer 2>/dev/null || true
    echo "  [✓] Enabled user update-user-flatpaks.timer"
  fi

  # Reload udev if udev rules were affected
  if command -v udevadm >/dev/null 2>&1; then
    sudo udevadm control --reload-rules 2>/dev/null || true
    sudo udevadm trigger 2>/dev/null || true
  fi
}

# Collect all files in system/
mapfile -t all_files < <(cd "$SYSTEM_DIR" && find . -type f | sed 's|^\./||' | sort)

# Non-interactive modes
MODE="interactive"
PATTERNS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -e|--existing)
      MODE="existing"
      shift
      ;;
    -a|--all)
      MODE="all"
      shift
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      MODE="pattern"
      PATTERNS+=("$1")
      shift
      ;;
  esac
done

# Ensure sudo permissions upfront
sudo -v

if [ "$MODE" = "all" ]; then
  echo "[+] Stowing all system files..."
  for rel in "${all_files[@]}"; do
    stow_file "$rel"
  done
  post_stow_services
  echo -e "\n${GREEN}[✓] Done!${NC}"
  exit 0
fi

if [ "$MODE" = "existing" ]; then
  echo "[+] Stowing files that exist on the system..."
  for rel in "${all_files[@]}"; do
    target="/$rel"
    if [ -e "$target" ] || [ -L "$target" ]; then
      stow_file "$rel"
    fi
  done
  post_stow_services
  echo -e "\n${GREEN}[✓] Done!${NC}"
  exit 0
fi

if [ "$MODE" = "pattern" ]; then
  echo "[+] Stowing files matching pattern(s): ${PATTERNS[*]}..."
  for rel in "${all_files[@]}"; do
    matched=false
    for pat in "${PATTERNS[@]}"; do
      if [[ "$rel" == *"$pat"* || "/$rel" == *"$pat"* ]]; then
        matched=true
        break
      fi
    done
    if [ "$matched" = true ]; then
      stow_file "$rel"
    fi
  done
  post_stow_services
  echo -e "\n${GREEN}[✓] Done!${NC}"
  exit 0
fi

# Determine which files are currently stowed
STOWED_BEFORE=()
for rel in "${all_files[@]}"; do
  if is_file_stowed "$rel"; then
    STOWED_BEFORE+=("$rel")
  fi
done

SELECTED=()
TREE_MENU_SCRIPT="$SCRIPT_DIR/system_tree_menu.py"

# Use curses interactive tree menu if available and running in a terminal
if [ -t 0 ] && command -v python3 >/dev/null 2>&1 && [ -f "$TREE_MENU_SCRIPT" ]; then
  TMP_CHOICES=$(mktemp)
  trap 'rm -f "$TMP_CHOICES"' EXIT

  if python3 "$TREE_MENU_SCRIPT" "$TMP_CHOICES"; then
    while IFS= read -r line || [ -n "$line" ]; do
      [ -n "$line" ] && SELECTED+=("$line")
    done < "$TMP_CHOICES"
  else
    echo "[!] Stow cancelled."
    exit 0
  fi
elif command -v whiptail >/dev/null 2>&1; then
  # Fallback to whiptail
  OPTIONS=()
  for rel in "${all_files[@]}"; do
    target="/$rel"
    repo_file="$SYSTEM_DIR/$rel"

    if is_file_stowed "$rel"; then
      desc="[stowed]"
      state="ON"
    elif [ -e "$target" ]; then
      if cmp -s "$repo_file" "$target" 2>/dev/null; then
        desc="[exists, match]"
      else
        desc="[exists, differs]"
      fi
      state="OFF"
    else
      desc="[not on system]"
      state="OFF"
    fi
    OPTIONS+=("$rel" "$desc" "$state")
  done

  CHOICES=$(whiptail --title "Stow System Files" --checklist \
    "Select system files to stow. Checked files will be symlinked to the repo.\nExisting system files will overwrite repo files before symlinking.\nUnchecking a currently stowed file will UNSTOW it." \
    24 88 15 \
    "${OPTIONS[@]}" 3>&1 1>&2 2>&3) || {
    echo "[!] Stow cancelled."
    exit 0
  }

  eval "SELECTED=($CHOICES)"
else
  echo "Error: Neither Python curses nor whiptail is available for interactive mode." >&2
  echo "Use --existing or specify files directly." >&2
  exit 1
fi

echo "[+] Syncing system files..."
for rel in "${all_files[@]}"; do
  is_selected=false
  for s in "${SELECTED[@]}"; do
    if [[ "$s" == "$rel" ]]; then
      is_selected=true
      break
    fi
  done

  was_stowed=false
  for s in "${STOWED_BEFORE[@]}"; do
    if [[ "$s" == "$rel" ]]; then
      was_stowed=true
      break
    fi
  done

  if [ "$is_selected" = true ]; then
    stow_file "$rel"
  elif [ "$was_stowed" = true ]; then
    unstow_file "$rel"
  fi
done

post_stow_services
echo -e "\n${GREEN}[✓] Stowing complete!${NC}"
