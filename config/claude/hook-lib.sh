#!/usr/bin/env bash
# Shared helpers for the `PreToolUse` hooks on `Bash`, sourced by them.

# Print each simple command in the Bash command `$1`, one per line,
# without leading variable assignments or wrappers like `sudo`, `timeout 60`, and `if`.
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
            if [[ $word =~ ^[A-Za-z_][A-Za-z0-9_]*= || $word =~ ^(sudo|time|nice|nohup|exec|command|env|!|if|then|elif|else|while|until|do)$ ]]; then
                words=("${words[@]:1}")
            elif [[ $word == timeout ]]; then
                # Also its options and durations, as in `timeout -k 5 60`.
                words=("${words[@]:1}")
                while [[ ${words[0]:-} =~ ^(-|[0-9.]+[smhd]?$) ]]; do
                    words=("${words[@]:1}")
                done
            else
                break
            fi
        done
        ((${#words[@]} > 0)) && printf '%s\n' "${words[*]}"
    done < <(tr '|&;(){}`' '[\n*]' <<<"$1")
}

# Print the Bash command `$1` without its single-quoted text.
# Nothing in single quotes runs (save `bash -c '...'`, which is rare),
# so a command or flag there is only a string, such as a pattern or test input.
# Double-quoted text stays, since a `"$(...)"` in it does run.
without_single_quoted() {
    local command="$1"
    local single_quoted="'[^']*'"
    while [[ $command =~ $single_quoted ]]; do
        command="${command/"${BASH_REMATCH[0]}"/}"
    done
    printf '%s\n' "$command"
}

# Print the hook output that makes Claude Code or Codex apply `$1` (`deny` or `ask`) for reason `$2`, then exit.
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
