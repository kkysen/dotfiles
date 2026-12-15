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
#
# `commit-msg` first runs `check-commit-message.sh`, beside this script, in every repo.
#
# `pre-push` skips the repo's own hook if it just passed for the same push, see `pre_push` below.
#
# On top of that, in repos with a `.pre-commit-config.yaml`,
# `post-commit` runs its `pre-commit`-stage hooks on each new commit
# that the `pre-commit` hook didn't already pass, see `check_commit` below.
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

# Where the `pre-commit` hook records the tree it last passed, for `post-commit` to skip it.
# Under the git dir, per worktree.
passed_tree_file() {
    git rev-parse --git-path pre-commit-passed-tree
}

say() {
    echo "post-commit: $*" >&2
}

# Whether the `git commit` that ran this hook was given `--no-verify` (or `-n`),
# read from its command line, since git doesn't tell hooks.
# Only for a `git commit` (or an alias for one) that the user ran:
# not for the ones `git rebase` and `git cherry-pick` run themselves for some picks,
# always with `-n` (and with `$GIT_REFLOG_ACTION` set),
# nor for their own picks, where `-n` and `--no-verify` mean something else.
no_verify_requested() {
    local args
    local arg
    local sub=
    local alias
    local skip_next=false
    local no_verify=false
    local i
    local c
    if [ -n "${GIT_REFLOG_ACTION:-}" ] || ! [ -r "/proc/$PPID/cmdline" ]; then
        return 1
    fi
    mapfile -d '' args <"/proc/$PPID/cmdline"
    for arg in "${args[@]:1}"; do
        if "$skip_next"; then
            skip_next=false
            continue
        fi
        if [ -z "$sub" ]; then
            # `git`'s own options, before the subcommand.
            case "$arg" in
                -c | -C | --git-dir | --work-tree | --namespace) skip_next=true ;;
                -*) ;;
                *) sub="$arg" ;;
            esac
            continue
        fi
        case "$arg" in
            --) break ;;
            --no-verify) no_verify=true ;;
            --verify) no_verify=false ;;
            --message | --file | --author | --date | --reuse-message | --reedit-message | --fixup | --squash | --template | --cleanup | --trailer | --pathspec-from-file) skip_next=true ;;
            --*) ;;
            -?*)
                # A cluster of short options, like `-anm`.
                # After one that takes a value, the rest of it is that value,
                # or the next argument is, if it's the last letter.
                for ((i = 1; i < ${#arg}; i++)); do
                    c="${arg:i:1}"
                    case "$c" in
                        n) no_verify=true ;;
                        [mFCct])
                            if [ "$i" -eq $((${#arg} - 1)) ]; then
                                skip_next=true
                            fi
                            break
                            ;;
                        # Values only when attached, like `-uno`.
                        [uS]) break ;;
                    esac
                done
                ;;
        esac
    done
    if [ "$sub" != commit ]; then
        alias="$(git config --get "alias.$sub" || true)"
        if [ "${alias%% *}" != commit ]; then
            return 1
        fi
    fi
    "$no_verify"
}

# Runs the repo's `pre-commit`-stage hooks on just the new commit, `HEAD`,
# since git runs the `pre-commit` hook only for `git commit`:
# not for the commits `git cherry-pick` and `git rebase` make,
# which run only `post-commit`.
# It doesn't block anything (git ignores `post-commit`'s status),
# it just says loudly which commit failed, and returns nonzero.
#
# Skipped when:
# * there's no `.pre-commit-config.yaml`.
# * `$SKIP_POST_COMMIT_CHECK` is set to anything non-empty,
#   since a rebase pick can't be given `--no-verify`.
#   `$SKIP` still skips individual hooks by id, as for `pre-commit` itself.
# * the `pre-commit` hook already passed this exact tree, as on a normal `git commit`.
# * it's a `git commit --no-verify`.
check_commit() {
    local tree
    local passed_tree
    local commit
    local from
    local was_clean=false
    local fixes
    local status=0
    if [ -n "${SKIP_POST_COMMIT_CHECK:-}" ] || ! [ -f .pre-commit-config.yaml ]; then
        return 0
    fi
    tree="$(git rev-parse 'HEAD^{tree}')"
    passed_tree="$(cat "$(passed_tree_file)" 2>/dev/null || true)"
    if [ "$tree" = "$passed_tree" ] || no_verify_requested; then
        return 0
    fi

    commit="$(git log -1 --format='%h %s' HEAD)"
    if ! command -v pre-commit >/dev/null; then
        say "can't check $commit: \`pre-commit\` isn't on \$PATH"
        return 1
    fi
    if git rev-parse --quiet --verify 'HEAD~' >/dev/null; then
        from="$(git rev-parse 'HEAD~')"
    else
        # A root commit: diff against the empty tree.
        from="$(git hash-object -t tree /dev/null)"
    fi
    if git diff --quiet && git diff --cached --quiet; then
        was_clean=true
    fi

    say "checking $commit"
    pre-commit run --hook-stage pre-commit --from-ref "$from" --to-ref "$(git rev-parse HEAD)" || status=$?
    if [ "$status" -eq 0 ]; then
        return 0
    fi

    # Don't leave a fixer's changes in the work tree, where they'd stop the rest of a rebase.
    # Save them instead, but only if the work tree was clean before,
    # so they can't be mixed up with changes of the user's own.
    if "$was_clean" && ! git diff --quiet; then
        fixes="$(git rev-parse --git-path post-commit-fixes.patch)"
        git diff --binary >"$fixes"
        git checkout --quiet -- :/
        say "undid the hooks' changes to the work tree; \`git apply $fixes\` to get them back"
    fi
    say "FAILED on $commit (exit status $status)"
    say "fix that commit before it lands, e.g. with \`git commit --amend\` or \`git rebase -i\`"
    return "$status"
}

# Runs the repo's `pre-push` hook, unless it just passed for this same push.
# `config/claude/push-check.sh` runs `git push --dry-run` with `$PRE_PUSH_RECORD` set
# before it asks the user about an agent's push, and that runs this hook too.
# So record what passed (the remote, and the refs and commits git gives on stdin),
# and skip the hook once for the real push, if it's still the same.
pre_push() {
    local refs
    local push
    local passed_file
    local passed
    refs="$(cat)"
    push="$*"$'\n'"$refs"
    passed_file="$(git rev-parse --git-path pre-push-passed)"
    passed="$(cat "$passed_file" 2>/dev/null || true)"
    rm -f "$passed_file" 2>/dev/null || true
    if [ -z "${PRE_PUSH_RECORD:-}" ] && [ "$push" = "$passed" ]; then
        echo "pre-push: already passed for these commits" >&2
        return 0
    fi
    # Not a pipe, which would fail under `pipefail` if the hook doesn't read its stdin.
    run_repo_hook "$@" < <(printf '%s' "${refs:+$refs$'\n'}")
    if [ -n "${PRE_PUSH_RECORD:-}" ] && [ -n "$hook" ]; then
        printf '%s\n' "$push" >"$passed_file"
    fi
}

case "$name" in
    pre-commit)
        run_repo_hook "$@"
        # Only `pre-commit`'s own hook script runs the `pre-commit`-stage hooks
        # that `post-commit` would otherwise run again.
        if [ -n "$hook" ] && grep -q 'File generated by pre-commit' "$hook"; then
            git write-tree >"$(passed_tree_file)"
        fi
        ;;
    commit-msg)
        # Not through `$PATH` or a repo's config: this checks every repo,
        # and `$0` is this directory's `commit-msg` link, so `${0%/*}` is this directory.
        "${0%/*}/check-commit-message.sh" "$@"
        run_repo_hook "$@"
        ;;
    post-commit)
        status=0
        run_repo_hook "$@" || status=$?
        check_commit || status=$?
        exit "$status"
        ;;
    pre-push)
        pre_push "$@"
        ;;
    *)
        run_repo_hook "$@"
        ;;
esac
