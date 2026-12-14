# dotfiles

Personal cross-machine dotfiles (Zsh, Git aliases, Vim, Ghostty, Hammerspoon, macOS Cursor, macOS / Windows VS Code).

## One-Click Install

### Full setup (macOS / Linux)
```bash
git clone --depth 1 --recurse-submodules --shallow-submodules https://github.com/LugeKit/dotfiles.git ~/dotfiles \
  && ~/dotfiles/start.sh -y
```

### Zsh + Git only (e.g. Linux server / Devbox)
```bash
git clone --depth 1 --recurse-submodules --shallow-submodules https://github.com/LugeKit/dotfiles.git ~/dotfiles \
  && ~/dotfiles/start.sh --zsh -y
```

### Windows VS Code
```powershell
# Symlink (requires Administrator or Windows Developer Mode)
New-Item -ItemType SymbolicLink -Path "$env:APPDATA\Code\User\settings.json" -Target "$HOME\dotfiles\win-vscode\settings.json" -Force
New-Item -ItemType SymbolicLink -Path "$env:APPDATA\Code\User\keybindings.json" -Target "$HOME\dotfiles\win-vscode\keybindings.json" -Force
```

> Run `./start.sh` without `-y` for interactive mode, or `./start.sh --help` for all options.
> If SSH keys are already set up, you can replace the HTTPS URL with `git@github.com:LugeKit/dotfiles.git`.

## What Zsh setup includes

Zero external dependencies (only `git` and `zsh`):
- Async git prompt (`git-prompt.zsh`) with exit-status indicator
- History deduplication, `HIST_IGNORE_SPACE`, Up/Down prefix history search
- Daily-cached `compinit` + case-insensitive & partial-word completion menu
- `zsh-autosuggestions` and `zsh-syntax-highlighting` (sourced in optimal order)
- Shared Git aliases in `git/config` loaded via `git config --global include.path`
- Auto-integration for `fzf` / `zoxide` when installed (silent fallback otherwise)

## Input Method (macOS)
1. Download Sogou
2. System Settings -> Keyboard -> Keyboard Shortcuts -> Modifier Keys: Caps Lock -> Globe/Earth key
