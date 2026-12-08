#!/usr/bin/env bash
# A Claude Code `PreToolUse` hook on `Bash`:
# refuse a `git commit` whose message is given inline with `-m` or `--message`.
#
# Composing a commit message as a shell argument kept mangling its backticks,
# since `\`` is right in some quoting contexts and wrong in others.
# Writing the message to a file with the `Write` tool and committing with `-F`
# has no shell quoting at all, so the mistake can't happen.
set -euo pipefail

command="$(jq -r '.tool_input.command // ""')"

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
            "Never give a commit message inline with `-m` or `--message` (see \"Prose formatting\" in `~/.claude/CLAUDE.md`). "
            + "Write the message with the `Write` tool to a scratch file, exactly as it should read, "
            + "re-read it against the prose rules, then run `git commit -F <file>` (or `--amend -F <file>`)."
        )
    }
}'
