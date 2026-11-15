#!/usr/bin/env bash
# Show a Windows toast for a Claude Code Notification hook event read from stdin.
#
# The toast names the project and session,
# and clicking it focuses the Windows Terminal tab the session runs in:
# it opens a `claude-focus:` URI, which `notify-windows.ps1` registers
# to run `focus-windows-terminal-tab.ps1`, which calls back into this script with `--set-tab-title`.
set -euo pipefail

dir="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"

# `--set-tab-title <pid> <pts> <title>`: set the title of the tab whose terminal is `/dev/pts/<pts>`,
# but only if that is still the terminal of Claude Code process `<pid>`,
# so a reused pts number never retitles an unrelated tab.
if [[ ${1:-} == --set-tab-title ]]; then
    pid="$2"
    tty="/dev/pts/$3"
    [[ "$(readlink "/proc/$pid/fd/0")" == "$tty" ]] || exit 1
    printf '\e]0;%s\a' "$4" >"$tty"
    exit
fi

input="$(cat)"
message="$(jq -r '.message // "Claude Code needs your attention"' <<<"$input")"
cwd="$(jq -r '.cwd // empty' <<<"$input")"
transcript="$(jq -r '.transcript_path // empty' <<<"$input")"

# The session's name: what `/rename` set, else the title Claude Code generated.
session=""
if [[ -f $transcript ]]; then
    session="$(rg -N '"type":"custom-title"' "$transcript" | tail -n1 | jq -r '.customTitle // empty' || true)"
    if [[ -z $session ]]; then
        session="$(rg -N '"type":"ai-title"' "$transcript" | tail -n1 | jq -r '.aiTitle // empty' || true)"
    fi
fi

title="Claude Code"
if [[ -n $cwd ]]; then
    title="$(basename "$cwd")"
fi
body="$message"
if [[ -n $session ]]; then
    body="$session"$'\n'"$message"
fi

# Find the Claude Code process and its terminal by walking up from this hook.
pid="$PPID"
tty=""
while ((pid > 1)); do
    fd0="$(readlink "/proc/$pid/fd/0" 2>/dev/null || true)"
    if [[ $fd0 == /dev/pts/* ]]; then
        tty="$fd0"
        break
    fi
    pid="$(ps -o ppid= -p "$pid" | tr -d ' ')"
done

launch=""
if [[ -n $tty ]]; then
    launch="claude-focus:${WSL_DISTRO_NAME:-Ubuntu}/${tty#/dev/pts/}/$pid"
fi

# `powershell.exe` takes about a second, so don't make Claude Code wait for it.
setsid -f powershell.exe -NoProfile -ExecutionPolicy Bypass \
    -File "$(wslpath -w "$dir/notify-windows.ps1")" \
    -Title "$title" -Body "$body" -Launch "$launch" \
    -FocusScript "$(wslpath -w "$dir/focus-windows-terminal-tab.ps1")" \
    -TitleHelper "$dir/notify-windows.sh" \
    </dev/null >/dev/null 2>&1 || true
