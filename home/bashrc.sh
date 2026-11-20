# shellcheck shell=bash
# `~/.bashrc`: executed by `bash`(1) for non-login shells.

# `home/functions.sh` exports its functions (`export -f`) specifically so
# they're usable in non-interactive subshells and scripts too, not just here,
# so source it before the interactive-only guard below, unlike everything after it.
# shellcheck source=home/functions.sh
. ~/.functions.sh

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# History
HISTCONTROL=ignoreboth
HISTSIZE=-1
HISTFILESIZE=-1
shopt -s histappend
shopt -s checkwinsize

# `less`: friendlier for non-text input files
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# Colored `grep`
if [ -x /usr/bin/dircolors ]; then
    if [ -r ~/.dircolors ]; then
        eval "$(dircolors -b ~/.dircolors)"
    else
        eval "$(dircolors -b)"
    fi
    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
fi

# Personal aliases
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'

# Notify when a long-running command finishes, e.g. `sleep 10; alert`
alias alert='notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(history|tail -n1|sed -e '\''s/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//'\'')"'

# Programmable completion
if ! shopt -oq posix; then
    if [ -f /usr/share/bash-completion/bash_completion ]; then
        # shellcheck source=/dev/null
        . /usr/share/bash-completion/bash_completion
    elif [ -f /etc/bash_completion ]; then
        # shellcheck source=/dev/null
        . /etc/bash_completion
    fi
fi

# Fallback prompt, used if `starship` isn't installed
PS1='\u@\h:\w\$ '

# On WSL, open links in the Windows default browser (Chrome); see `config/wsl-browser.sh`.
if [ -n "${WSL_DISTRO_NAME:-}" ]; then
    export BROWSER="$HOME/.local/bin/wsl-browser"
fi

export WIN_HOME=/mnt/c/Users/kkyse
export DOWNLOADS="$WIN_HOME/Downloads"

export ONE_DRIVE="$WIN_HOME/OneDrive"
export ONE_HOME="$ONE_DRIVE/Khyber"

# --- Tool hooks ---
# These assume `scripts/bootstrap.sh` has already installed everything.
# A missing tool here is a hard error on purpose, not a silent skip.

# `~/.profile` sources `~/.path.sh` before sourcing this file,
# but non-login shells (e.g. a new terminal tab, `tmux`) skip `~/.profile` entirely
# and source this file directly, so re-source it here too. `mise` below needs it on `$PATH`.
# shellcheck source=home/path.sh
. "$HOME/.path.sh"

# `mise` (runtime version manager: `node`, `npm`, ...; also manages `uv`, `bun`, `claude`).
eval "$(mise activate bash)"

# `zoxide` (smarter `cd`)
eval "$(zoxide init bash)"

# `fzf`
eval "$(fzf --bash)"

# `atuin` (shell history search/sync)
# `--disable-up-arrow` because Ctrl + R already does the same,
# and overriding the up arrow gets in the way of a lot of quick uses.
# `--disable-ai` so that typing `?` doesn't launch AI
# while I'm trying to type something else.
# Sourced before `starship` below: it's what pulls in `bash-preexec`.
# `starship init bash` only registers itself through `precmd_functions`/`preexec_functions`
# if `bash-preexec` is already loaded when it runs;
# otherwise it silently folds other tools' hooks into a hidden
# `$STARSHIP_PROMPT_COMMAND` string it `eval`s instead.
eval "$(atuin init bash --disable-up-arrow --disable-ai)"

# `starship` prompt (overrides the fallback `PS1` above)
eval "$(starship init bash)"

# Completions
eval "$(bat --completion bash)"
eval "$(rustup completions bash cargo)"
eval "$(delta --generate-completion bash)"
eval "$(dua completions bash)"
eval "$(gh completion -s bash)"
eval "$(just --completions bash)"
eval "$(procs --gen-completion-out bash)"
eval "$(rg --generate complete-bash)"
eval "$(rustup completions bash)"
eval "$(uv generate-shell-completion bash)"
