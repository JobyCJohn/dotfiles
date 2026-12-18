# WSL zsh, mirroring terminal-pwsh/Microsoft.PowerShell_profile.ps1:
# emacs line editing, fzf Ctrl+t / Ctrl+r / Alt+c, git branch picker on Alt+g / F4,
# and the same oh-my-posh prompt. Ctrl+a belongs to Zellij; press Ctrl+a Ctrl+a for beginning-of-line.

typeset -U path
path=("$HOME/.local/bin" $path)
export EDITOR=nvim VISUAL=nvim

# History
HISTFILE=~/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt append_history inc_append_history share_history
setopt hist_ignore_all_dups hist_ignore_space hist_reduce_blanks
setopt auto_cd interactive_comments no_beep extended_glob

# Completion
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# Line editing: emacs keys, as PSReadLine is set up on Windows
bindkey -e
bindkey '^[[1;5C' forward-word      # Ctrl+Right
bindkey '^[[1;5D' backward-word     # Ctrl+Left
bindkey '^[[3~'   delete-char       # Delete
bindkey '^[[H'    beginning-of-line # Home
bindkey '^[[F'    end-of-line       # End
bindkey '^[[Z'    reverse-menu-complete  # Shift+Tab
WORDCHARS=${WORDCHARS/\/}           # Ctrl+w stops at /

# fzf: Ctrl+t files, Ctrl+r history, Alt+c cd. Ubuntu's fzf 0.44 predates `fzf --zsh`.
if (( $+commands[fzf] )); then
    export FZF_DEFAULT_OPTS="--layout=reverse --border=rounded --info=inline --ansi --cycle \
--bind=ctrl-d:half-page-down,ctrl-u:half-page-up \
--color=bg:-1,fg:#eeeeee,bg+:#5e2750,fg+:#ffffff,hl:#e95420,hl+:#ff9b71,pointer:#e95420,marker:#e95420,prompt:#e95420,info:#aea79f,header:#aea79f,border:#77216f"
    export FZF_CTRL_T_OPTS="--scheme=path --prompt='Files > ' --header='Tab: select | Enter: insert | Esc: cancel'"
    export FZF_ALT_C_OPTS="--scheme=path --no-multi --prompt='Directory > ' --header='Enter: change directory | Esc: cancel'"
    export FZF_CTRL_R_OPTS="--no-multi --prompt='History > ' --header='Enter: insert command | Esc: cancel'"
    if (( $+commands[fd] )); then
        export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
        export FZF_CTRL_T_COMMAND=$FZF_DEFAULT_COMMAND
        export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'
    fi
    for f in /usr/share/doc/fzf/examples/key-bindings.zsh /usr/share/doc/fzf/examples/completion.zsh; do
        [[ -r $f ]] && source $f
    done

    # Alt+g / F4: pick a local git branch and insert it, quoted
    _fzf_git_branch() {
        git rev-parse --git-dir &>/dev/null || return 0
        local branch
        branch=$(git branch --format='%(refname:short)' |
            fzf --height=40% --no-multi --no-preview --prompt='Branch > ' \
                --header='Enter: insert branch | Esc: cancel')
        [[ -n $branch ]] && LBUFFER+=${(q-)branch}
        zle reset-prompt
    }
    zle -N _fzf_git_branch
    bindkey '^[g'   _fzf_git_branch   # Alt+g
    bindkey '^[OS'  _fzf_git_branch   # F4
    bindkey '^[[14~' _fzf_git_branch  # F4 (some terminals)
fi

(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"

alias ls='ls --color=auto'
alias ll='ls -lah'
alias vim=nvim

# Prompt: the theme shared with Windows pwsh
if (( $+commands[oh-my-posh] )) && [[ -r ~/.oh-my-posh/spaceship.omp.json ]]; then
    eval "$(oh-my-posh init zsh --config ~/.oh-my-posh/spaceship.omp.json)"

    # The theme reports the folder to Zellij with OSC 9;9 so new panes open there. Zellij runs on
    # Windows, so a Linux path means nothing to it: drop the sequence, and report /mnt/<drive>
    # folders as their Windows path instead.
    _wsl_report_folder() {
        PS1=${PS1//$'\e]9;9;'[^$'\e']#$'\e\\'/}
        if [[ $PWD == /mnt/[a-z] || $PWD == /mnt/[a-z]/* ]]; then
            local rest=${PWD#/mnt/?}
            print -rn -- $'\e]9;9;'"${(U)PWD[6]}:${${rest:-/}//\//\\}"$'\e\\'
        fi
    }
    precmd_functions+=(_wsl_report_folder)
fi

[[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
    source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
# Must be sourced last
[[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
    source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
