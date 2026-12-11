#!/usr/bin/env bash
# Print Claude Code's `/usage` screen, read from a real `claude` session run hidden in `tmux`.
# Only the unmodified `claude` binary touches the login; this script just types `/usage` and reads the screen.
# Opening the screen sends no message to the model.
#
# Usage: claude-usage [--raw]
#   --raw  print the whole captured screen instead of only the usage lines
set -euo pipefail

raw=false
if [ "${1:-}" = --raw ]; then
    raw=true
fi

session="claude-usage-$$"
screen_file="$(mktemp)"
cleanup() {
    tmux kill-session -t "$session" 2>/dev/null || true
    rm -f "$screen_file"
}
trap cleanup EXIT

# Wait until the screen shows text matching a fixed string, up to a number of tenths of a second.
wait_for() {
    local text="$1"
    local tenths="$2"
    local i
    for ((i = 0; i < tenths; i++)); do
        if tmux capture-pane -p -t "$session" | rg -q -F -- "$text"; then
            return 0
        fi
        sleep 0.1
    done
    echo "claude-usage: timed out waiting for \"$text\"; screen:" >&2
    tmux capture-pane -p -t "$session" >&2
    return 1
}

# Run in an empty folder of our own, so no project's files or instructions load.
# The first run there asks whether to trust the folder; answer yes once, and later runs skip the question.
work_dir="${XDG_DATA_HOME:-$HOME/.local/share}/claude-usage"
mkdir -p "$work_dir"
tmux new-session -d -s "$session" -x 160 -y 50 -c "$work_dir" \
    systemd-run --user --scope --quiet --collect --slice=claude.slice claude
wait_for_either() {
    local i
    for ((i = 0; i < 300; i++)); do
        local screen
        screen="$(tmux capture-pane -p -t "$session")"
        if printf '%s' "$screen" | rg -q -F 'trust this folder'; then
            echo trust
            return 0
        fi
        if printf '%s' "$screen" | rg -q -F 'Claude Code v'; then
            echo ready
            return 0
        fi
        sleep 0.1
    done
    echo "claude-usage: timed out waiting for the prompt; screen:" >&2
    tmux capture-pane -p -t "$session" >&2
    return 1
}
first_screen="$(wait_for_either)"
if [ "$first_screen" = trust ]; then
    # Keys sent as soon as the prompt draws are dropped, so give it a moment between each.
    sleep 1
    tmux send-keys -t "$session" Down
    sleep 0.5
    tmux send-keys -t "$session" Enter
    wait_for 'Claude Code v' 300
fi
sleep 1
tmux send-keys -t "$session" -l '/usage'
sleep 0.5
tmux send-keys -t "$session" Enter
wait_for '% used' 300
sleep 1
tmux capture-pane -p -t "$session" >"$screen_file"

if $raw; then
    cat "$screen_file"
else
    rg -F -e 'Current session' -e 'Current week' -e '% used' -e 'Resets' "$screen_file"
fi
