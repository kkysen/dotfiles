#!/usr/bin/env bash
# A `PreToolUse` hook on `Bash` for Claude Code and Codex:
# refuse running `grep` or `find` as a command, since `rg` and `fd` do everything they do,
# including filtering piped output (`... | rg -q x`).
# Scripts the command runs aren't affected, only the command itself.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=hook-lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/hook-lib.sh"

command="$(jq -r '.tool_input.command // ""')"
# Drop single-quoted text first: nothing in it runs (save `bash -c '...'`, which is rare),
# and a `grep` there is only a string, such as a pattern or test input.
# Double-quoted text stays, since a `"$(grep ...)"` in it does run.
single_quoted="'[^']*'"
while [[ $command =~ $single_quoted ]]; do
    command="${command/"${BASH_REMATCH[0]}"/}"
done

while IFS= read -r cmd; do
    case "$cmd" in
    grep | grep\ * | egrep\ * | fgrep\ * | find | find\ *)
        decide deny "Use \`rg\` instead of \`grep\`, and \`fd\` instead of \`find\`, including on piped output (\`... | rg -q x\`)."
        ;;
    esac
done < <(commands_in "$command")
