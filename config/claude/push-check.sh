#!/usr/bin/env bash
# A `PreToolUse` hook on `Bash` for Claude Code and Codex:
# make every `git push` ask the user first, even in auto mode,
# since a push is only ever done when the user asked for that specific one.
#
# Before asking, it runs the same push with `--dry-run`, which runs the `pre-push` hooks
# and says what would be pushed, without pushing it.
# If that fails (a hook, a non-fast-forward, a stale lease), the push is refused without asking.
# Otherwise the user is asked with a summary: each branch, where it goes, and whether it's forced.
# `config/git/hooks/dispatch.sh` then skips the `pre-push` hook of the real push,
# if it's for the same commits.
#
# The push has to be a command of its own, with no variables or quotes:
# then the prompt has no long command around it,
# and the dry run sees the same repo and arguments that the push will.
#
# `$1` is the decision for a push that would succeed, `ask` by default.
# Codex passes `deny`, since it doesn't support `ask` yet and would run the push anyway.
# Then the push is refused with the same summary, for the user to run it themselves.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=hook-lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/hook-lib.sh"

decision="${1:-ask}"
input="$(cat)"
command="$(jq -r '.tool_input.command // ""' <<<"$input")"

# A hook that times out (600 s by default) doesn't block its command,
# so the dry run has to end before that.
dry_run_timeout="${PUSH_CHECK_TIMEOUT:-540}"

# `git`, any options (like `-C <path>`), then the `push` subcommand, so `git stash push` passes.
# `force-push` is an alias in `home/gitconfig`.
git_push='^git(([[:space:]]+-[Cc])?[[:space:]]+-[^[:space:]]*|[[:space:]]+-[Cc][[:space:]]+[^[:space:]]+)*[[:space:]]+(force-)?push([[:space:]]|$)'

pushes=false
while IFS= read -r cmd; do
    if [[ $cmd =~ $git_push ]]; then
        pushes=true
    fi
done < <(commands_in "$command")
"$pushes" || exit 0

out="$(mktemp)"
err="$(mktemp)"

# Block the push if this script itself fails:
# only exit status 2 does that, and any other failure would let the push run.
# shellcheck disable=SC2329 # `trap` runs it.
on_exit() {
    local status=$?
    rm -f "$out" "$err"
    if ((status != 0)); then
        echo "\`push-check.sh\` failed with status $status, so the push was refused." >&2
        exit 2
    fi
}
trap on_exit EXIT

# Ask the user about the push described by `$1`, or refuse it if they can't be asked.
decide_push() {
    if [[ $decision == ask ]]; then
        decide ask "$1"
    fi
    decide "$decision" "You can't push, since you can't ask the user to approve it here.
Show the user this summary and command, so they can run it themselves:
$1
In \`$PWD\`: \`$command\`"
}

refuse_form() {
    decide deny "$1
Run each \`git push\` as a Bash command of its own, so the user can see what it pushes:
\`git [-C <path>] push [<options>] [<remote> [<refspec>...]]\`, optionally with its output redirected to a file.
Write every argument out: no variables, quotes, \`~\`, pipes, or other commands before or after it.
If this command only mentions a push in text, write that text with your file-writing tool instead."
}

# Drop the redirections at the end, which don't change what's pushed.
redirect='^(.*[^[:space:]])[[:space:]]+(2>&1|[12&]?>>?[[:space:]]*[[:alnum:]_./-]+)[[:space:]]*$'
while [[ $command =~ $redirect ]]; do
    command="${BASH_REMATCH[1]}"
done

# Only characters that Bash passes on as they are, so splitting at spaces gives the real arguments.
literal='^[[:alnum:]_./:=@+,^%~ -]+$'
[[ $command =~ $literal ]] || refuse_form "This command does more than push, or has arguments that can't be read without running it."
tilde='(^|[ =:])~'
[[ ! $command =~ $tilde ]] || refuse_form "This push has a \`~\` in it."
read -ra words <<<"$command"
[[ ${words[0]} == git ]] || refuse_form "This command doesn't start with \`git\`."

# The dry run happens before the user agrees to anything,
# so only options known not to run other programs (as `-c` and `--receive-pack` can) are let through.
git_options=()
i=1
while [[ ${words[i]:-} == -C ]]; do
    git_options+=(-C "${words[i + 1]:-}")
    i=$((i + 2))
done
subcommand="${words[i]:-}"
args=("${words[@]:i + 1}")
force=()
case "$subcommand" in
    push) ;;
    force-push) force+=(--force-with-lease) ;;
    *) refuse_form "\`$subcommand\` isn't allowed between \`git\` and \`push\`; only \`-C <path>\` is." ;;
esac

no_verify=false
for arg in "${args[@]}"; do
    case "$arg" in
        --dry-run) exit 0 ;;
        --force | --force-with-lease | --force-with-lease=* | --mirror | --prune) force+=("$arg") ;;
        --no-verify) no_verify=true ;;
        --all | --atomic | --branches | --delete | --follow-tags | --force-if-includes | --porcelain | --progress | --no-progress | --quiet | --set-upstream | --tags | --verbose) ;;
        --*) refuse_form "\`$arg\` isn't an option this check knows." ;;
        -*)
            [[ $arg =~ ^-[dfnquv]+$ ]] || refuse_form "\`$arg\` isn't an option this check knows."
            # `-n` is `--dry-run`.
            [[ $arg != *n* ]] || exit 0
            [[ $arg != *f* ]] || force+=("$arg")
            ;;
        +*) force+=("$arg") ;;
    esac
done

cd "$(jq -r '.cwd // "."' <<<"$input")"

# `--no-quiet` since `--quiet` would hide what's pushed.
status=0
PRE_PUSH_RECORD=1 GIT_TERMINAL_PROMPT=0 timeout "$dry_run_timeout" \
    git "${git_options[@]}" "$subcommand" "${args[@]}" --dry-run --porcelain --no-quiet \
    </dev/null >"$out" 2>"$err" || status=$?

if ((status == 124)); then
    decide_push "The \`pre-push\` hooks did NOT finish in $dry_run_timeout s, so what this pushes is unknown: \`$command\`"
elif ((status != 0)); then
    decide deny "The push would fail, so the user wasn't asked. \`git push --dry-run\`, which runs the \`pre-push\` hooks, exited with status $status:
$(cat "$out" "$err" | tail -n 60 | tail -c 6000)"
fi

# Print `$1` commits, like `1 commit` or `2 commits`.
commits() {
    if (($1 == 1)); then
        echo "1 commit"
    else
        echo "$1 commits"
    fi
}

# Print what happens to one ref, from its line of `git push --porcelain`:
# the flag `$1` and the summary `$2`, which is `<old>..<new>`, or `<old>...<new>` if forced.
describe_update() {
    local counts
    case "$1" in
        ' ')
            if counts="$(git "${git_options[@]}" rev-list --count "$2" 2>/dev/null)"; then
                echo "adds $(commits "$counts")"
            else
                echo "$2"
            fi
            ;;
        +)
            # The remote's old commit may not have been fetched.
            if counts="$(git "${git_options[@]}" rev-list --left-right --count "${2%% *}" 2>/dev/null)"; then
                echo "FORCED, replaces $(commits "${counts%%$'\t'*}") with $(commits "${counts##*$'\t'}")"
            else
                echo "FORCED, replaces commits that aren't fetched here"
            fi
            ;;
        -) echo "DELETED" ;;
        '*') echo "new" ;;
        =) echo "already up to date" ;;
    esac
}

# Print a ref name without its `refs/heads/`.
short_ref() {
    echo "${1#refs/heads/}"
}

summary=""
remote=""
while IFS= read -r line; do
    if [[ $line == "To "* ]]; then
        # `https://github.com/<owner>/<repo>.git` and `git@github.com:<owner>/<repo>.git` as `<owner>/<repo>`.
        remote="${line#To }"
        remote="${remote#https://github.com/}"
        remote="${remote#git@github.com:}"
        remote="${remote%.git}"
    elif [[ $line =~ ^([ +*=-])$'\t'([^$'\t']*):([^$'\t:']+)$'\t'(.*)$ ]]; then
        flag="${BASH_REMATCH[1]}"
        from="$(short_ref "${BASH_REMATCH[2]}")"
        to="$(short_ref "${BASH_REMATCH[3]}")"
        update="${BASH_REMATCH[4]}"
        ref="\`$to\`"
        if [[ -n $from && $from != "$to" ]]; then
            ref="\`$from\` as \`$to\`"
        fi
        summary+="Push $ref to \`$remote\`: $(describe_update "$flag" "$update")."$'\n'
    fi
done <"$out"

if ((${#force[@]} > 0)); then
    summary+="Force options: \`${force[*]}\`."
else
    summary+="No force options."
fi
if "$no_verify"; then
    summary+=$'\n'"\`--no-verify\`: the \`pre-push\` hooks are SKIPPED."
fi
decide_push "$summary"
