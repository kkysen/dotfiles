#!/usr/bin/env bash
# Shared helpers for the Claude Code `PreToolUse` hooks on `Bash`, sourced by them.

# Print each simple command in the Bash command `$1`, one per line,
# without leading variable assignments or wrappers like `sudo` and `time`.
# Commands are split at `|`, `&`, `;`, `(`, `)`, `{`, `}`, backticks, and newlines.
# Quotes aren't parsed, so a separator inside a string splits it too;
# that can only add commands to check, never hide one.
commands_in() {
    local line
    local word
    local -a words
    while IFS= read -r line; do
        read -ra words <<<"$line"
        while ((${#words[@]} > 0)); do
            word="${words[0]}"
            if [[ $word =~ ^[A-Za-z_][A-Za-z0-9_]*= || $word =~ ^(sudo|time|nice|nohup|exec|command|env|!)$ ]]; then
                words=("${words[@]:1}")
            else
                break
            fi
        done
        ((${#words[@]} > 0)) && printf '%s\n' "${words[*]}"
    done < <(tr '|&;(){}`' '[\n*]' <<<"$1")
}

# Print the hook output that makes Claude Code apply `$1` (`deny` or `ask`) for reason `$2`, then exit.
decide() {
    jq -n --arg decision "$1" --arg reason "$2" '{
        hookSpecificOutput: {
            hookEventName: "PreToolUse",
            permissionDecision: $decision,
            permissionDecisionReason: $reason
        }
    }'
    exit 0
}
