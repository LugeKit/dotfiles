#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AUTO_YES=false
ONLY_ZSH=false

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  -y, --yes     Non-interactive mode (accept all default paths and confirmations)
      --zsh     Only set up Zsh (submodules, .zshrc, and shared git aliases)
  -h, --help    Show this help message

Examples:
  ./start.sh              # Interactive setup
  ./start.sh -y           # One-click full setup with defaults
  ./start.sh --zsh -y     # One-click Zsh + Git setup only (great for Linux/devbox)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -y|--yes)
            AUTO_YES=true
            shift
            ;;
        --zsh)
            ONLY_ZSH=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

# Helper function to get path input
get_path() {
    local desc=$1
    local default=$2
    local path=""

    if [[ "$AUTO_YES" == true ]]; then
        echo "${default/#\~/$HOME}"
        return 0
    fi

    read -r -p "Enter $desc [$default]: " path
    path=${path:-$default}
    echo "${path/#\~/$HOME}"
}

# Helper function to confirm action
# Returns 0 (true) if user confirms, 1 (false) otherwise
confirm() {
    local prompt=$1
    local response=""

    if [[ "$AUTO_YES" == true ]]; then
        return 0
    fi

    read -r -p "$prompt [Y/n/space to skip]: " response
    if [[ -z "$response" || "$response" =~ ^[Yy]$ ]]; then
        return 0
    else
        return 1
    fi
}

# Helper function to append configuration idempotently
append_config() {
    local file_path=$1
    local source_line=$2
    local match_pattern=${3:-$source_line}

    if [[ -f "$file_path" ]]; then
        if grep -qF "$match_pattern" "$file_path"; then
            echo "Configuration already present in $file_path"
        else
            printf '\n%s\n' "$source_line" >> "$file_path"
            echo "Configuration added to $file_path"
        fi
    else
        mkdir -p "$(dirname "$file_path")"
        printf '%s\n' "$source_line" > "$file_path"
        echo "Created $file_path and added configuration."
    fi
}

# Helper function to create symlink safely
link_config() {
    local target_dir=$1
    local link_name=$2
    local source_path=$3

    mkdir -p "$target_dir"
    local target_path="$target_dir/$link_name"

    if [[ -L "$target_path" ]]; then
        echo "Symlink $target_path already exists."
    elif [[ -e "$target_path" ]]; then
        echo "Warning: $target_path exists and is not a symlink. Skipping."
    else
        ln -s "$source_path" "$target_path"
        echo "Linked $source_path to $target_path"
    fi
}

# --- Configuration Setup ---

DOTFILES_DIR=$(get_path "dotfiles path" "$SCRIPT_DIR")
ZSHRC_PATH=$(get_path ".zshrc path" "$HOME/.zshrc")

if [[ "$ONLY_ZSH" == false ]]; then
    VIMRC_PATH=$(get_path ".vimrc path" "$HOME/.vimrc")
    GHOSTTY_DIR=$(get_path "Ghostty config dir" "$HOME/.config/ghostty")
    HAMMERSPOON_DIR=$(get_path "Hammerspoon dir" "$HOME/.hammerspoon")
    CURSOR_DIR=$(get_path "Cursor config dir" "$HOME/Library/Application Support/Cursor/User")
    VSCODE_DIR=$(get_path "VS Code config dir" "$HOME/Library/Application Support/Code/User")
fi

echo ""
echo "----------------------------------------------------------------"
echo "Configuration Summary:"
echo "Dotfiles Dir:    $DOTFILES_DIR"
echo "Zshrc Path:      $ZSHRC_PATH"
if [[ "$ONLY_ZSH" == false ]]; then
    echo "Vimrc Path:      $VIMRC_PATH"
    echo "Ghostty Dir:     $GHOSTTY_DIR"
    echo "Hammerspoon Dir: $HAMMERSPOON_DIR"
    echo "Cursor Dir:      $CURSOR_DIR"
    echo "VS Code Dir:     $VSCODE_DIR"
fi
echo "----------------------------------------------------------------"
echo ""

if ! confirm "Proceed with installation?"; then
    echo "Installation cancelled."
    exit 0
fi

# --- Installation Steps ---

# 1. Git Submodules
if confirm "Initialize git submodules?"; then
    echo "Updating git submodules..."
    if ! (git -C "$DOTFILES_DIR" submodule update --init --recursive --depth 1 \
        || git -C "$DOTFILES_DIR" submodule update --init --recursive); then
        echo "Error: failed to init git submodules. Check your network or dotfiles path." >&2
        exit 1
    fi
fi

# 2. Shared Git Configuration (via include.path so local ~/.gitconfig stays intact)
if command -v git >/dev/null 2>&1 && [[ -f "$DOTFILES_DIR/git/config" ]]; then
    if confirm "Include shared Git aliases in global ~/.gitconfig?"; then
        if git config --global --get-all include.path 2>/dev/null | grep -qxF "$DOTFILES_DIR/git/config"; then
            echo "Git include.path already configured."
        else
            git config --global --add include.path "$DOTFILES_DIR/git/config"
            echo "Added $DOTFILES_DIR/git/config to git global include.path"
        fi
    fi
fi

# 3. Zsh Configuration
if confirm "Configure Zsh?"; then
    append_config "$ZSHRC_PATH" "source \"$DOTFILES_DIR/zsh/init.zsh\"" "zsh/init.zsh"
fi

if [[ "$ONLY_ZSH" == false ]]; then
    # 4. Vim Configuration
    if confirm "Configure Vim?"; then
        append_config "$VIMRC_PATH" "source $DOTFILES_DIR/vim/init.vimrc" "vim/init.vimrc"
    fi

    # 5. Ghostty Configuration
    if confirm "Configure Ghostty?"; then
        link_config "$GHOSTTY_DIR" "config" "$DOTFILES_DIR/ghostty/config"
    fi

    # 6. macOS-only Configurations (Hammerspoon, Cursor & VS Code)
    OS="$(uname -s)"
    if [[ "$OS" == "Darwin" ]]; then
        if confirm "Configure Hammerspoon?"; then
            link_config "$HAMMERSPOON_DIR" "init.lua" "$DOTFILES_DIR/hammerspoon/init.lua"
        fi

        if confirm "Configure Cursor?"; then
            link_config "$CURSOR_DIR" "settings.json" "$DOTFILES_DIR/mac-cursor/settings.json"
            link_config "$CURSOR_DIR" "keybindings.json" "$DOTFILES_DIR/mac-cursor/keybindings.json"
        fi

        if confirm "Configure VS Code?"; then
            link_config "$VSCODE_DIR" "settings.json" "$DOTFILES_DIR/mac-vscode/settings.json"
            link_config "$VSCODE_DIR" "keybindings.json" "$DOTFILES_DIR/mac-vscode/keybindings.json"
        fi
    else
        echo "Non-macOS ($OS) detected. Skipping Hammerspoon, Cursor, and VS Code configuration."
    fi
fi

echo ""
echo "Setup completed. Please reopen your terminal or run: exec zsh"
