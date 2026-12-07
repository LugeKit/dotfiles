_comp_dir="${_ZSH_DOTFILES_DIR:-${${(%):-%x}:A:h}}"

# --- History ---
HISTFILE="${HISTFILE:-$HOME/.zsh_history}"
HISTSIZE=100000
SAVEHIST=100000
setopt SHARE_HISTORY          # share history across sessions
setopt EXTENDED_HISTORY       # record timestamp & duration
setopt HIST_IGNORE_ALL_DUPS   # remove older duplicate entries
setopt HIST_IGNORE_SPACE      # skip commands starting with a space
setopt HIST_REDUCE_BLANKS     # trim superfluous blanks

# --- Navigation ---
setopt AUTO_CD                # type directory name to cd
setopt AUTO_PUSHD             # push old dir onto directory stack
setopt PUSHD_IGNORE_DUPS      # no duplicate dirs on stack
setopt PUSHD_SILENT           # don't print dir stack after pushd/popd

# --- Prefix history search with Up/Down arrows ---
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[OA' up-line-or-beginning-search
bindkey '^[OB' down-line-or-beginning-search
[[ -n "${terminfo[kcuu1]:-}" ]] && bindkey "${terminfo[kcuu1]}" up-line-or-beginning-search
[[ -n "${terminfo[kcud1]:-}" ]] && bindkey "${terminfo[kcud1]}" down-line-or-beginning-search

# --- Completions ---
[[ -d "$HOME/.zsh/completions" ]] && fpath=("$HOME/.zsh/completions" $fpath)
[[ -n "${HOMEBREW_PREFIX:-}" && -d "$HOMEBREW_PREFIX/share/zsh/site-functions" ]] \
    && fpath=("$HOMEBREW_PREFIX/share/zsh/site-functions" $fpath)

autoload -Uz compinit
() {
    setopt local_options extended_glob
    local zcompdump="${ZDOTDIR:-$HOME}/.zcompdump"
    if [[ ! -f "$zcompdump" || -n ${zcompdump}(#qN.mh+24) ]]; then
        compinit -d "$zcompdump"
    else
        compinit -C -d "$zcompdump"
    fi
}

# https://thevaluable.dev/zsh-completion-guide-examples/
zstyle ':completion:*' menu select
zstyle ':completion:*' squeeze-slashes true
zstyle ':completion:*' matcher-list '' 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompcache"
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*:descriptions' format '%F{yellow}-- %d --%f'

# --- Autosuggestions (configure before sourcing) ---
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=20
ZSH_AUTOSUGGEST_MANUAL_REBIND=1
if [[ -f "$_comp_dir/zsh-autosuggestions/zsh-autosuggestions.zsh" ]]; then
    source "$_comp_dir/zsh-autosuggestions/zsh-autosuggestions.zsh"
fi

unset _comp_dir
