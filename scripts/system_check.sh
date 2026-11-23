#!/usr/bin/env bash
#
# scripts/system_check.sh
# Compare files defined in the dotfiles system/ directory against the live root filesystem.
#
set -u


SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SYSTEM_DIR="$DOTFILES_ROOT/system"

# Formatting / Colors (disabled if output is redirected or NO_COLOR is set)
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  GREEN='\033[0;32m'
  YELLOW='\033[0;33m'
  RED='\033[0;31m'
  CYAN='\033[0;36m'
  MAGENTA='\033[0;35m'
  BOLD='\033[1m'
  NC='\033[0m'
else
  GREEN=''
  YELLOW=''
  RED=''
  CYAN=''
  MAGENTA=''
  BOLD=''
  NC=''
fi

SHOW_DIFF=false
ONLY_DIFFS=false
ONLY_CHANGED=false
ONLY_MISSING=false
ONLY_SUMMARY=false
FILTER=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS] [FILTER]

Compare files in dotfiles/system/ against the live system root (/).

Categories checked:
  - MATCH:      File exists and is identical (1:1) to dotfiles
  - DIFF:       File exists on system, but content differs
  - MISSING:    File is in dotfiles, but does not exist on system
  - NO ACCESS:  Target file exists but cannot be read (try running with sudo)

Options:
  -d, --diff       Show diffs inline for files that differ
  -D, --diff-only  Show only files that differ, with their diffs
  -c, --changed    Show only files with differences or missing from system
  -m, --missing    Show only files missing from the system
  -s, --summary    Show only the summary counts
  -h, --help       Show this help message

Arguments:
  FILTER           Optional substring filter on file paths (e.g. 'udev', 'systemd')

Examples:
  $(basename "$0")          # Quick glance status of all system files
  $(basename "$0") -d       # Status with inline diffs for any differences
  $(basename "$0") -D       # Only files that differ, with their diffs
  $(basename "$0") -c       # Only changed or missing files
  $(basename "$0") systemd  # Filter by name or path
EOF
}

# Parse options
while [[ $# -gt 0 ]]; do
  case "$1" in
    -d|--diff)
      SHOW_DIFF=true
      shift
      ;;
    -D|--diff-only)
      SHOW_DIFF=true
      ONLY_DIFFS=true
      shift
      ;;
    -c|--changed)
      ONLY_CHANGED=true
      shift
      ;;
    -m|--missing)
      ONLY_MISSING=true
      shift
      ;;
    -s|--summary)
      ONLY_SUMMARY=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -[!-]* ) # combined short options like -dc, -cd
      opts="${1#-}"
      shift
      for (( i=0; i<${#opts}; i++ )); do
        opt="${opts:$i:1}"
        case "$opt" in
          d) SHOW_DIFF=true ;;
          D) SHOW_DIFF=true; ONLY_DIFFS=true ;;
          c) ONLY_CHANGED=true ;;
          m) ONLY_MISSING=true ;;
          s) ONLY_SUMMARY=true ;;
          h) usage; exit 0 ;;
          *) echo "Unknown option: -$opt" >&2; usage >&2; exit 1 ;;
        esac
      done
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      if [ -z "$FILTER" ]; then
        FILTER="$1"
      else
        echo "Unexpected argument: $1" >&2
        usage >&2
        exit 1
      fi
      shift
      ;;
  esac
done

if [ ! -d "$SYSTEM_DIR" ]; then
  echo "Error: system directory not found at $SYSTEM_DIR" >&2
  exit 1
fi

print_status() {
  local tag="$1"
  local color="$2"
  local file="$3"
  local note="${4:-}"
  printf "${color}%-11s${NC} %s" "$tag" "$file"
  if [ -n "$note" ]; then
    printf " %s" "$note"
  fi
  printf "\n"
}

print_diff() {
  local repo_file="$1"
  local target_path="$2"
  local rel_path="$3"

  local color_flag=""
  if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && diff --color=auto /dev/null /dev/null 2>/dev/null; then
    color_flag="--color=always"
  fi

  echo
  diff -u $color_flag \
    --label "dotfiles:system/$rel_path" \
    --label "system:$target_path" \
    "$repo_file" "$target_path" 2>/dev/null | sed 's/^/  /' || true
  echo
}

count_stowed=0
count_match=0
count_diff=0
count_missing=0
count_unreadable=0
count_total=0

if [ "$ONLY_SUMMARY" = false ]; then
  echo -e "${BOLD}Checking system files against live system (/)...${NC}"
  echo "------------------------------------------------------------------------"
fi

while IFS= read -r repo_file; do
  rel_path="${repo_file#$SYSTEM_DIR/}"
  target_path="/$rel_path"

  # Apply filter if provided
  if [ -n "$FILTER" ]; then
    if [[ "$rel_path" != *"$FILTER"* && "$target_path" != *"$FILTER"* ]]; then
      continue
    fi
  fi

  ((count_total++))

  if [ ! -e "$target_path" ] && [ ! -L "$target_path" ]; then
    ((count_missing++))
    if [ "$ONLY_SUMMARY" = false ] && [ "$ONLY_DIFFS" = false ]; then
      print_status "[MISSING]" "$RED" "$target_path"
    fi
  elif [ -e "$target_path" ] && [ ! -r "$target_path" ]; then
    ((count_unreadable++))
    if [ "$ONLY_SUMMARY" = false ] && [ "$ONLY_DIFFS" = false ]; then
      print_status "[NO ACCESS]" "$MAGENTA" "$target_path" "(permission denied)"
    fi
  elif cmp -s "$repo_file" "$target_path"; then
    is_stowed=false
    if [ -L "$target_path" ]; then
      link_target="$(readlink -f "$target_path" 2>/dev/null || true)"
      real_repo="$(readlink -f "$repo_file" 2>/dev/null || true)"
      if [ -n "$link_target" ] && [ "$link_target" = "$real_repo" ]; then
        is_stowed=true
      fi
    fi

    if [ "$is_stowed" = true ]; then
      ((count_stowed++))
      if [ "$ONLY_SUMMARY" = false ] && [ "$ONLY_CHANGED" = false ] && [ "$ONLY_MISSING" = false ] && [ "$ONLY_DIFFS" = false ]; then
        print_status "[STOWED]" "$CYAN" "$target_path"
      fi
    else
      ((count_match++))
      if [ "$ONLY_SUMMARY" = false ] && [ "$ONLY_CHANGED" = false ] && [ "$ONLY_MISSING" = false ] && [ "$ONLY_DIFFS" = false ]; then
        note=""
        if [ -L "$target_path" ]; then
          note="(external symlink)"
        fi
        print_status "[MATCH]" "$GREEN" "$target_path" "$note"
      fi
    fi
  else
    ((count_diff++))
    if [ "$ONLY_SUMMARY" = false ] && [ "$ONLY_MISSING" = false ]; then
      note=""
      if [ -L "$target_path" ]; then
        note="(symlink target differs)"
      fi
      print_status "[DIFF]" "$YELLOW" "$target_path" "$note"
      if [ "$SHOW_DIFF" = true ]; then
        print_diff "$repo_file" "$target_path" "$rel_path"
      fi
    fi
  fi
done < <(find "$SYSTEM_DIR" -type f | sort)

if [ "$ONLY_SUMMARY" = false ]; then
  echo "------------------------------------------------------------------------"
fi

# Print summary
printf "${BOLD}Summary:${NC} "
printf "${CYAN}%d stowed${NC}, " "$count_stowed"
printf "${GREEN}%d match (1:1 copied)${NC}, " "$count_match"
printf "${YELLOW}%d with diffs${NC}, " "$count_diff"
printf "${RED}%d missing${NC}" "$count_missing"
if [ "$count_unreadable" -gt 0 ]; then
  printf ", ${MAGENTA}%d unreadable${NC}" "$count_unreadable"
fi
printf " (Total: %d)\n" "$count_total"

