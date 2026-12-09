#!/usr/bin/env bash
# A `PreToolUse` hook on `Bash` for Claude Code and Codex:
# refuse a `git commit` whose message is given inline with `-m` or `--message`.
#
# Composing a commit message as a shell argument kept mangling its backticks,
# since `\`` is right in some quoting contexts and wrong in others.
# Writing the message to a file with the `Write` tool and committing with `-F`
# has no shell quoting at all, so the mistake can't happen.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=hook-lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/hook-lib.sh"

# A `-m` in single quotes is only text, such as a label naming this hook.
command="$(without_single_quoted "$(jq -r '.tool_input.command // ""')")"

# `git`, then `commit` as a later word (allowing `git -C <path> commit`).
git_commit='(^|[^[:alnum:]_./-])git([[:space:]]+[^[:space:]]+)*[[:space:]]+commit([[:space:]]|$)'
# `-m`, `-m<msg>`, combined short flags ending in `m` like `-am`, or `--message`.
inline_message='(^|[[:space:]])(-[[:alpha:]]*m|--message)([[:space:]=]|$|[^[:space:]])'

[[ $command =~ $git_commit ]] || exit 0
[[ $command =~ $inline_message ]] || exit 0

jq -n '{
    hookSpecificOutput: {
        hookEventName: "PreToolUse",
        permissionDecision: "deny",
        permissionDecisionReason: (
            "Never give a commit message inline with `-m` or `--message` (see \"Prose formatting\" in `~/.codex/AGENTS.md`). "
            + "Write the message to a scratch file with your file-writing tool (`Write` in Claude Code), exactly as it should read, "
            + "re-read it against the prose rules, then run `git commit -F <file>` (or `--amend -F <file>`)."
        )
    }
}'
