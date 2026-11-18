#!/bin/bash
# Not `#!/usr/bin/env bash`: searching this `$PATH` for `bash` triples the cost of every hook.

# Every git hook, for every repo, through the global `core.hooksPath` in `home/gitconfig`.
# Each hook in this directory is a symlink to this script, which dispatches on its name.
#
# Setting `core.hooksPath` makes git stop looking in the repo's own `.git/hooks`,
# where `pre-commit install` and other tools put their hooks,
# so this runs the repo's own hook of the same name, if it has one, same as git would.
#
# A few hooks are left out on purpose, so a repo's own one of those doesn't run:
# * `push-to-checkout`: just having one changes what a push to a checked-out branch does,
#   so chaining to a missing one can't be done faithfully.
# * `reference-transaction` and `post-index-change`: git runs them on every ref update
#   and index write (hundreds of times in a 30-commit rebase), and even a do-nothing hook
#   costs a few milliseconds each time, which made such a rebase take seconds, not milliseconds.
# * `fsmonitor-watchman`, which git never looks up here: `core.fsmonitor` names its path.
set -euo pipefail

# Most hooks do nothing but find the repo's own,
# so that path avoids starting any other process.
name="${0##*/}"

# Sets `$git_common_dir` to the repo's common git dir,
# where its hooks are, even from a linked worktree.
# Read from the files git itself reads, rather than `git rev-parse --git-common-dir`,
# which as its own process would cost more than the rest of this script.
find_git_common_dir() {
    local git_dir=
    local line
    local common
    if [ -n "${GIT_DIR:-}" ]; then
        git_dir="$GIT_DIR"
    elif [ -d .git ]; then
        git_dir=.git
    elif [ -f .git ]; then
        # A linked worktree's `.git` file: `gitdir: <path>`.
        read -r line <.git
        git_dir="${line#gitdir: }"
    fi
    if [ -z "$git_dir" ]; then
        # Just in case: git runs hooks from the top of the work tree, or with `$GIT_DIR` set.
        git_common_dir="$(git rev-parse --git-common-dir)"
    elif [ -f "$git_dir/commondir" ]; then
        read -r common <"$git_dir/commondir"
        case "$common" in
            /*) git_common_dir="$common" ;;
            *) git_common_dir="$git_dir/$common" ;;
        esac
    else
        git_common_dir="$git_dir"
    fi
}

# Sets `$hook` to the repo's own hook named `$name`, or to nothing if it has none.
find_repo_hook() {
    find_git_common_dir
    hook="$git_common_dir/hooks/$name"
    # Not this script itself, e.g. if a repo's `.git/hooks` links back here.
    if ! [ -x "$hook" ] || [ "$hook" -ef "$0" ]; then
        hook=
    fi
}

# Runs the repo's own hook named `$name`, if it has one, and returns its status.
run_repo_hook() {
    find_repo_hook
    if [ -n "$hook" ]; then
        "$hook" "$@"
    fi
}

run_repo_hook "$@"
