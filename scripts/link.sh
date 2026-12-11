#!/usr/bin/env bash

# Symlinks the tracked config files into `$HOME`, backing up anything already there.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

echo_and_run() {
    echo "$@"
    "$@"
}

link() {
    local src="$DOTFILES_DIR/$1"
    local dest="$HOME/$2"
    if [ "$dest" -ef "$src" ]; then
        # Do nothing if they're the same file already (resolving to the same thing).
        return
    fi
    mkdir -p "$(dirname "$dest")"
    if [ -L "$dest" ]; then
        # Remove any symlink since it's not the same file.
        echo_and_run rm "$dest"
    elif [ -e "$dest" ]; then
        if cmp -s "$dest" "$src"; then
            # If it exists with the same content, just remove it.
            # But re-link so that it's the same file, not just the same content.
            echo_and_run rm "$dest"
        else
            # If it exists with a different content, back it up.
            mkdir -p "$(dirname "$BACKUP_DIR/$2")"
            echo_and_run mv "$dest" "$BACKUP_DIR/$2"
        fi
    fi
    echo_and_run ln -s "$src" "$dest"
}

link home/path.sh .path.sh
link home/functions.sh .functions.sh
link home/profile.sh .profile
# `bash` reads only the first one of
# * `~/.bash_profile`
# * `~/.bash_login`
# * `~/.profile`
# that exists, so link the same file to all three.
# Otherwise a pre-existing (even empty) one of these silently shadows the others
# and none of its setup ever runs.
link home/profile.sh .bash_profile
link home/profile.sh .bash_login
link home/bashrc.sh .bashrc
link home/gitconfig .gitconfig
link config/git/hooks .config/git/hooks
link config/git/ignore .config/git/ignore
link config/claude/settings.json .claude/settings.json
link config/claude/CLAUDE.md .claude/CLAUDE.md
# Shared with every coding agent; `CLAUDE.md` imports it from here.
link config/agents/AGENTS.md .codex/AGENTS.md
link config/claude/statusline-command.sh .claude/statusline-command.sh
link config/claude/notify-windows.sh .claude/notify-windows.sh
link config/claude/question-first.sh .claude/question-first.sh
link config/claude/agent-prompt-check.sh .claude/agent-prompt-check.sh
link config/claude/commit-message-check.sh .claude/commit-message-check.sh
link config/claude/kill-check.sh .claude/kill-check.sh
link config/claude/search-tool-check.sh .claude/search-tool-check.sh
link config/claude/push-check.sh .claude/push-check.sh
link config/claude/tmpfs-output-check.sh .claude/tmpfs-output-check.sh
# Codex runs the same `Bash` hooks, from its own directory.
link config/codex/hooks.json .codex/hooks.json
link config/claude/commit-message-check.sh .codex/hooks/commit-message-check.sh
link config/claude/kill-check.sh .codex/hooks/kill-check.sh
link config/claude/search-tool-check.sh .codex/hooks/search-tool-check.sh
link config/claude/push-check.sh .codex/hooks/push-check.sh
link config/claude/skills/delegating .claude/skills/delegating
link config/claude/skills/rebasing-and-stacking .claude/skills/rebasing-and-stacking
link config/wsl-browser.sh .local/bin/wsl-browser
link config/claude/claude-usage.sh .local/bin/claude-usage
link config/starship.toml .config/starship.toml
link config/atuin/config.toml .config/atuin/config.toml
link config/systemd/user/rclone-gdrive.service .config/systemd/user/rclone-gdrive.service
link config/systemd/user/claude.slice .config/systemd/user/claude.slice

# Make an `rclone` remote if it doesn't exist yet, which opens a browser to log in.
# Only from a terminal, so CI and other non-interactive runs skip it.
rclone_remote() {
    local name="$1"
    if [ -t 0 ] && ! grep -qxF "$name:" < <(rclone listremotes); then
        echo_and_run rclone config create "$@"
    fi
}

# Google Drive, which the mount below needs.
rclone_remote gdrive drive scope=drive
# OneDrive. Not mounted, since the Windows OneDrive app already syncs it to `C:\Users\<user>\OneDrive`.
rclone_remote onedrive onedrive

# Start the Google Drive mount at login.
# Skipped where there's no systemd user instance (e.g. WSL without `systemd=true`).
if systemctl --user daemon-reload 2>/dev/null; then
    if ! systemctl --user is-enabled --quiet rclone-gdrive.service; then
        echo_and_run systemctl --user enable rclone-gdrive.service
    fi
    # Also (re)tries it after an earlier run skipped it for having no `gdrive` remote yet.
    if ! systemctl --user is-active --quiet rclone-gdrive.service; then
        echo_and_run systemctl --user start rclone-gdrive.service
    fi
fi

# `ccache` masquerade symlinks (see `home/path.sh`).
# They must point at the real `ccache` binary, not its `mise` shim,
# since a shim dispatches on its own name, which here is the compiler's.
# `mise which` resolves through `latest`, so this survives `ccache` upgrades.
ccache_dir="$HOME/.local/lib/ccache"
ccache_bin="$(mise which ccache)"
mkdir -p "$ccache_dir"
# Besides the plain names, also the versioned (`gcc-15`, `clang-24`)
# and target-prefixed (`aarch64-linux-gnu-gcc`) ones that are installed.
# `c89` and `c99` don't need one: they're scripts that run `gcc` from `$PATH`.
compilers=(cc c++ gcc g++ clang clang++)
for path in /usr/bin/{gcc,g++,clang,clang++}-[0-9]* /usr/bin/*-linux-gnu-{gcc,g++} /usr/bin/*-linux-gnu-{gcc,g++}-[0-9]*; do
    if [ -x "$path" ]; then
        compilers+=("$(basename "$path")")
    fi
done
for compiler in "${compilers[@]}"; do
    if [ "$(readlink "$ccache_dir/$compiler" 2>/dev/null)" != "$ccache_bin" ]; then
        echo_and_run ln -sfn "$ccache_bin" "$ccache_dir/$compiler"
    fi
done

# Under WSL, let apps set Windows Terminal tab titles in WSL profiles
# (see `scripts/allow_windows_terminal_app_titles.py`).
if [ -n "${WSL_DISTRO_NAME:-}" ] && windows_local_app_data="$(cd /mnt/c && cmd.exe /c 'echo %LOCALAPPDATA%' 2>/dev/null | tr -d '\r')"; then
    local_app_data="$(wslpath "$windows_local_app_data")"
    for settings in "$local_app_data"/Packages/Microsoft.WindowsTerminal*_8wekyb3d8bbwe/LocalState/settings.json; do
        if [ -f "$settings" ]; then
            "$DOTFILES_DIR/scripts/allow_windows_terminal_app_titles.py" "$settings" "$local_app_data/Microsoft/Windows Terminal/Fragments/Microsoft.WSL"
        fi
    done
fi

# T3 Code (installed by `bootstrap.sh`) keeps its settings in JSON files that also hold its own state,
# so set our keys in them (`$2`, a JSON object) rather than linking the files.
# Only while T3 Code is closed, so it and this script never both write a file.
set_t3_settings() {
    local file="$1"
    local want="$2"
    local current
    current="$(cat "$file" 2>/dev/null || echo '{}')"
    if [ "$(jq --argjson want "$want" '. + $want == .' <<<"$current")" = true ]; then
        return
    fi
    # Not piped straight into `rg -q`: it exits at the first match,
    # and under `pipefail` the `SIGPIPE` that kills `tasklist.exe` fails the whole check.
    local processes
    processes="$(cd /mnt/c && tasklist.exe /FI 'IMAGENAME eq T3 Code (Beta).exe' /NH 2>/dev/null | tr -d '\r')"
    if rg -qF 'T3 Code' <<<"$processes"; then
        echo "Quit T3 Code and rerun link.sh to set its settings in $file." >&2
        return
    fi
    mkdir -p "$(dirname "$file")"
    jq --argjson want "$want" '. + $want' <<<"$current" >"$file.tmp"
    echo_and_run mv "$file.tmp" "$file"
}
if [ -n "${WSL_DISTRO_NAME:-}" ] && windows_user_profile="$(cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')"; then
    # Run only the WSL backend, since the agents it drives (`claude`, `codex`) and the projects are all in WSL.
    # These are the keys Settings → Sharing & access → WSL backend → Use only WSL saves.
    set_t3_settings "$(wslpath "$windows_user_profile")/.t3/userdata/desktop-settings.json" \
        "$(jq -n --arg distro "$WSL_DISTRO_NAME" '{wslBackendEnabled: true, wslDistro: $distro, wslOnly: true}')"
    # The WSL backend's own settings: start new threads the way `config/claude/settings.json` starts sessions.
    # T3 Code always passes a model and a permission mode, overriding Claude Code's own defaults,
    # so give it the same ones: Opus (`"model": "opus"`) in auto mode.
    # No effort option, so Claude Code picks it from its own settings (`effortLevel`, `modelSettings`).
    set_t3_settings "$HOME/.t3/userdata/settings.json" \
        '{"defaultModelSelection": {"instanceId": "claudeAgent", "model": "claude-opus-5-5"}, "defaultRuntimeMode": "auto"}'
fi

if [ -d "$BACKUP_DIR" ]; then
    echo
    echo "Pre-existing files backed up under $BACKUP_DIR"
fi
