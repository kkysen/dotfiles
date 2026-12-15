#!/usr/bin/env bash
# A `PreToolUse` hook on `Bash` for Claude Code and Codex:
# make every `git push` ask the user first, even in auto mode,
# since a push is only ever done when the user asked for that specific one.
#
# `$1` is the decision, `ask` by default.
# Codex passes `deny`, since it doesn't support `ask` yet and would run the push anyway.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=hook-lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/hook-lib.sh"

decision="${1:-ask}"
command="$(jq -r '.tool_input.command // ""')"

# `git`, any options (like `-C <path>`), then the `push` subcommand, so `git stash push` passes.
# `force-push` is an alias in `home/gitconfig`.
git_push='^git(([[:space:]]+-[Cc])?[[:space:]]+-[^[:space:]]*|[[:space:]]+-[Cc][[:space:]]+[^[:space:]]+)*[[:space:]]+(force-)?push([[:space:]]|$)'

while IFS= read -r cmd; do
    if [[ $cmd =~ $git_push ]]; then
        decide "$decision" "Pushing needs the user's go-ahead for this specific push."
    fi
done < <(commands_in "$command")
