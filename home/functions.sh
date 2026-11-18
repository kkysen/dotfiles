# shellcheck shell=bash
# Functions
#
# `export -f` each one so it's usable in subshells, too
# (e.g. `bash -c '...'`, scripts), not just this interactive shell:
# a plain function definition is local to the shell that defines it,
# but `bash`'s environment (which subshells inherit) can carry functions, too,
# if exported explicitly.

rc() {
    # shellcheck source=home/bashrc.sh
    . ~/.bashrc
}

export -f rc

path() {
    echo "$PATH" | tr ':' '\n'
}

export -f path

ls() {
    exa "$@"
}

export -f ls

# Run Claude Code, and everything it starts, inside `claude.slice`,
# so they all share one memory cap (`~/.config/systemd/user/claude.slice`)
# and the kernel kills the biggest job instead of WSL running out of memory.
# `OOMPolicy=continue` keeps Claude Code running when that job is killed:
# a scope's default, `stop`, would stop the whole scope, Claude Code with it.
claude() {
    systemd-run --user --scope --quiet --collect --slice=claude.slice -p OOMPolicy=continue claude "$@"
}

export -f claude

# `pre-commit install` refuses to run while `core.hooksPath` is set,
# as `home/gitconfig` sets it for every repo,
# even though it always installs into the repo's own `.git/hooks`,
# which `config/git/hooks/dispatch.sh` still runs.
# So hide `core.hooksPath` from it, for `install` only,
# by appending an empty value (which it takes as unset) through `$GIT_CONFIG_COUNT`.
pre-commit() {
    if [ "${1:-}" = install ]; then
        local count="${GIT_CONFIG_COUNT:-0}"
        env "GIT_CONFIG_COUNT=$((count + 1))" "GIT_CONFIG_KEY_$count=core.hooksPath" "GIT_CONFIG_VALUE_$count=" pre-commit "$@"
    else
        command pre-commit "$@"
    fi
}

export -f pre-commit
