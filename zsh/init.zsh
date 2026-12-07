# Resolve this directory dynamically so dotfiles can live anywhere
_ZSH_DOTFILES_DIR="${${(%):-%x}:A:h}"

# Deduplicate PATH and fpath automatically
typeset -U path PATH fpath FPATH

# 1. Prompt & completions/history/autosuggestions
source "$_ZSH_DOTFILES_DIR/prompt.zsh"
source "$_ZSH_DOTFILES_DIR/completions.zsh"

# 2. Shortcuts (cross-platform color ls, 0-fork detection)
case "$OSTYPE" in
    darwin*|*bsd*)
        alias ll='ls -lG'
        alias la='ls -laG'
        ;;
    *)
        alias ll='ls -l --color=auto'
        alias la='ls -la --color=auto'
        ;;
esac
alias py3='python3'

# 3. Git helper functions (git aliases live in dotfiles/git/config via include.path)
gpw() {
    git add --all && git commit --amend --no-edit && git push -f
}

grs() {
    local reply
    read -q "reply?Discard ALL tracked & untracked changes (git add --all && reset --hard HEAD)? [y/N] "
    echo ""
    if [[ "$reply" =~ ^[Yy]$ ]]; then
        git add --all && git reset --hard HEAD
    fi
}

# 4. Optional modern CLI integrations (zero-dependency fallback when not installed)
if (( $+commands[fzf] )); then
    source <(fzf --zsh) 2>/dev/null || true
fi
if (( $+commands[zoxide] )); then
    eval "$(zoxide init zsh)"
fi

# 5. Syntax highlighting MUST be sourced last
if [[ -f "$_ZSH_DOTFILES_DIR/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]]; then
    source "$_ZSH_DOTFILES_DIR/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
fi

unset _ZSH_DOTFILES_DIR
