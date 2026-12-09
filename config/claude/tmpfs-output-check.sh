#!/usr/bin/env bash
# A `PreToolUse` hook on `Bash` for Claude Code:
# refuse rendering images, PDFs, or video into RAM-backed tmpfs (`/tmp`, the scratchpad, `/dev/shm`).
#
# `/tmp` is tmpfs on this WSL machine, and filling it has crashed WSL.
# `AGENTS.md` already says big outputs go on disk, e.g. a gitignored `.scratch/`,
# but an agent still rendered five rounds of full-page PNGs into the scratchpad.
# This only sees renderers called directly in the command, not ones inside a script it runs.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=hook-lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/hook-lib.sh"

command="$(jq -r '.tool_input.command // ""')"

renderers='pdftoppm|pdftocairo|magick|convert|gs|soffice|libreoffice|inkscape|rsvg-convert|typst|ffmpeg'
# shellcheck disable=SC2016 # `$TMPDIR` is matched literally, not expanded.
tmpfs_path='(^|[[:space:]"'\''=])(/tmp/|/dev/shm/|\$TMPDIR|\$\{TMPDIR)'

while IFS= read -r cmd; do
    program="${cmd%% *}"
    program="${program##*/}"
    if [[ $program =~ ^($renderers)$ && $cmd =~ $tmpfs_path ]]; then
        decide deny "\`$program\` here writes into \`/tmp\` or another tmpfs, which is RAM: filling it crashes WSL.
Render images, PDFs, and video on disk instead, in a gitignored \`.scratch/\` in the repo,
and delete them when done."
    fi
done < <(commands_in "$command")
