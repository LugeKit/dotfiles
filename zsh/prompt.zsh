_prompt_dir="${_ZSH_DOTFILES_DIR:-${${(%):-%x}:A:h}}"

if [[ -f "$_prompt_dir/git-prompt/git-prompt.zsh" ]]; then
    source "$_prompt_dir/git-prompt/git-prompt.zsh"
    [[ -f "$_prompt_dir/git-prompt/examples/ascii.zsh" ]] && source "$_prompt_dir/git-prompt/examples/ascii.zsh"

    ZSH_THEME_GIT_PROMPT_PREFIX="["
    ZSH_THEME_GIT_PROMPT_SUFFIX="] "
    ZSH_THEME_GIT_PROMPT_SEPARATOR=""
    ZSH_THEME_GIT_PROMPT_CLEAN=""
    ZSH_THEME_GIT_PROMPT_UNTRACKED="u"

    PROMPT='%F{red}%n%f %F{blue}%1~%f $(gitprompt)%(?.%F{green}>%f.%F{red}>%f) '
else
    PROMPT='%F{red}%n%f %F{blue}%1~%f %(?.%F{green}>%f.%F{red}>%f) '
fi

unset _prompt_dir
