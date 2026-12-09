#!/usr/bin/env bash
# A `PreToolUse` hook on `Bash` for Claude Code and Codex:
# refuse running `grep` or `find` as a command, since `rg` and `fd` do everything they do,
# including filtering piped output (`... | rg -q x`).
# Scripts the command runs aren't affected, only the command itself.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=hook-lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/hook-lib.sh"

command="$(without_single_quoted "$(jq -r '.tool_input.command // ""')")"

while IFS= read -r cmd; do
    case "$cmd" in
    grep | grep\ * | egrep\ * | fgrep\ * | find | find\ *)
        decide deny "Use \`rg\` instead of \`grep\`, and \`fd\` instead of \`find\`, including on piped output (\`... | rg -q x\`)."
        ;;
    esac
done < <(commands_in "$command")
