#!/usr/bin/env bash
# A `PreToolUse` hook on `Bash` for Claude Code and Codex:
# refuse killing processes by name (`pkill`, `killall`, `pgrep ... | xargs kill`).
#
# `pkill -f` matches its own shell's command line, which has killed the running job itself,
# and a name-based kill of `rclone` would also have killed an unrelated `rclone mount`.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=hook-lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/hook-lib.sh"

command="$(jq -r '.tool_input.command // ""')"

while IFS= read -r cmd; do
    case "$cmd" in
    pkill | pkill\ * | killall | killall\ * | xargs\ kill | xargs\ kill\ * | xargs\ *\ kill | xargs\ *\ kill\ *)
        decide deny "Never kill processes by name (\`pkill\`, \`killall\`, \`pgrep ... | xargs kill\`).
List candidates with \`pgrep -a\`, check each one, then \`kill\` exact PIDs.
For your own background jobs, use the task-stop tool instead."
        ;;
    esac
done < <(commands_in "$command")
