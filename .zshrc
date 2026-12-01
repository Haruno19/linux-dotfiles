# .NET SDK installed in ~/.dotnet (this machine only)
export DOTNET_ROOT="$HOME/.dotnet"
export PATH="$DOTNET_ROOT:$DOTNET_ROOT/tools:$PATH"

# History
HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt HIST_IGNORE_DUPS SHARE_HISTORY HIST_IGNORE_SPACE

git_prompt_info() {
  local branch
  branch=$(git symbolic-ref --short HEAD 2>/dev/null) || return
  local dirty
  [[ -n $(git status --porcelain 2>/dev/null) ]] \
    && dirty="${ZSH_THEME_GIT_PROMPT_DIRTY}" \
    || dirty="${ZSH_THEME_GIT_PROMPT_CLEAN}"
  echo "${ZSH_THEME_GIT_PROMPT_PREFIX}${branch}${dirty}${ZSH_THEME_GIT_PROMPT_SUFFIX}"
}
setopt PROMPT_SUBST
source ~/.zsh/cdimascio-lambda.zsh

autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

bindkey -e
bindkey '^[[A' history-beginning-search-backward
bindkey '^[[B' history-beginning-search-forward
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^H' backward-kill-word

source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
source /usr/share/zsh/plugins/zsh-shift-select/zsh-shift-select.plugin.zsh

alias cd=z
alias zed=zeditor

eval "$(zoxide init zsh)"
eval "$(fzf --zsh)"

# AeroShell: plain `yay` / `yay -Syu` also upgrades held Plasma/Qt and rebuilds
# VistaThemePlasma when needed (~/.AeroShell/update.sh). `command yay -Syu` skips this.
yay() {
    if [[ $# -eq 0 || ( $# -eq 1 && ( $1 == -Syu || $1 == -Syyu ) ) ]]; then
        ~/.AeroShell/update.sh --auto
    else
        command yay "$@"
    fi
}

# macOS-style `open`: open a folder in Dolphin, or a file in its default app (default: .)
open() {
    local target
    if [ $# -eq 0 ]; then
        target=.
    else
        target=$1
    fi
    if [ -d "$target" ]; then
        dolphin --new-window "$target" &>/dev/null &!
    else
        xdg-open "$target" &>/dev/null &!
    fi
}
