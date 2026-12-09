#!/usr/bin/env bash

# Installs the CLI tools this dotfiles setup depends on.
set -euo pipefail

is_command() {
    command -v "$1" >/dev/null 2>&1
}

is_apt_package_installed() {
    dpkg -s "$1" >/dev/null 2>&1
}

# LLVM/Clang dev-branch builds from https://apt.llvm.org/,
# since Ubuntu's own repo only carries the last two stable LLVM branches, not the dev branch.
llvm_apt_list=/etc/apt/sources.list.d/apt.llvm.org.list
if [ ! -f "$llvm_apt_list" ]; then
    set -x
    wget -qO- https://apt.llvm.org/llvm-snapshot.gpg.key | sudo tee /etc/apt/trusted.gpg.d/apt.llvm.org.asc
    echo "deb http://apt.llvm.org/$(lsb_release -cs)/ llvm-toolchain-$(lsb_release -cs) main" |
        sudo tee "$llvm_apt_list"
    sudo apt update
    set +x
fi
# `apt.llvm.org` only ever publishes major-version-suffixed packages
# (`clang-23`, not `clang`), so find whichever major version is newest,
# rather than hardcoding one that'll go stale as the dev branch advances.
llvm_version="$(apt-cache search '^clang-[0-9]+$' | sed -E 's/^clang-([0-9]+).*/\1/' | sort -n | tail -1)"

# Install via `apt`, for system packages not available via `mise`/`cargo`/`brew`.
# One package per line, for single-line diffs when adding one.
apt_packages=(
    build-essential
    "clang-$llvm_version"
    "clang-format-$llvm_version"
    "clang-tidy-$llvm_version"
    "clang-tools-$llvm_version"
    fuse3 # `fusermount3`, for `rclone mount`
    gdb
    # Playwright's Chromium builds (and headless shell) link it even headless;
    # it's the one shared library they need that nothing else here pulls in.
    libasound2t64
    # `openssl-sys`, which a lot of crates pull in transitively
    # (anything on `git2`/`libgit2-sys`, `reqwest`, ...), locates OpenSSL
    # only via `pkg-config`, and needs the headers, not just the runtime.
    # Without both, a `cargo install`/`cargo binstall` source build
    # fails at the `-sys` crate's build script rather than at compile time.
    libssl-dev
    # `perf`, for profiling (cache misses, cycles, ...).
    # Not `linux-tools-generic`: on Ubuntu 26.04 `perf` is its own package,
    # one build for any kernel, so it runs under WSL's Microsoft kernel too.
    linux-perf
    "lld-$llvm_version"
    "lldb-$llvm_version"
    "llvm-$llvm_version"
    pkg-config
    poppler-utils
    socat # for `claude`'s sandbox
    # `claude`'s `/voice` records through SoX (`rec`), and in WSL2
    # it needs SoX's PulseAudio backend to reach WSLg's audio server.
    sox
    libsox-fmt-pulse
    # Not in `mise`'s registry, and upstream only releases source tarballs,
    # so `apt`'s prebuilt package is the fastest way to get it.
    tig
    tree
    unzip
    xdg-utils
)
for package in "${apt_packages[@]}"; do
    if ! is_apt_package_installed "$package"; then
        set -x
        sudo apt install -y "$package"
        set +x
    fi
done

# `mise` (runtime version manager: `node`, `npm`, ...)
if ! is_command mise; then
    set -x
    curl -fsSL https://mise.run | sh
    set +x
fi
# On a fresh machine, `~/.local/bin` doesn't exist yet,
# since it isn't in `/etc/skel`.
# So `~/.profile`'s `PATH` addition for it never ran at login.
# The line above just created the directory,
# so add it to `PATH` here too.
export PATH="$HOME/.local/bin:$PATH"

# `mise` disabled `cargo-binstall`'s `quick-install` strategy by default in 2026.7.6,
# since QuickInstall binaries are unsigned third-party builds,
# not published by the crate maintainer.
# Without it, crates with no binaries of their own on their GitHub releases
# (e.g. `tokei`, below) always fall back to a full source compile.
# Re-enable it: we're fine trusting QuickInstall.
# This setting doesn't exist on `mise` versions older than 2026.7.6
# (this script doesn't update an already-installed `mise`),
# so tolerate that failing instead of aborting the whole script over it.
mise settings set cargo.binstall_quickinstall true 2>/dev/null || true

# Install via `mise`.
# These are checksummed prebuilt binaries, not the more dangerous `curl | sh`.
# Entries not in `mise`'s registry use its generic `github` backend instead
# (`github:owner/repo`, the same way `ccache` above is `github:ccache/ccache`).
mise_packages=(
    atuin
    bat
    bun
    cargo-binstall
    cargo:cargo-insta # `cargo-insta`/`aqua:mitsuhiko/insta` doesn't support linux/arm64
    ccache
    claude
    delta
    deno
    dua
    fd
    ffmpeg
    fzf
    gcloud
    gh
    github:bvaisvil/zenith # crates.io: `zenith`
    github:dalance/procs # crates.io: `procs`
    github:ogham/exa # crates.io: `exa`
    # GitHub repo moved to `wild-linker/wild`; crates.io's `wild` is an
    # unrelated, older, non-binary crate (the actual crate is `wild-linker`).
    github:wild-linker/wild
    github:your-tools/ruplacer # crates.io: `ruplacer`
    gitui
    hyperfine
    imagemagick
    jj
    jq
    just
    lsd
    mold
    ninja
    node
    npm
    pre-commit
    rclone
    ripgrep
    sccache
    sd
    shellcheck
    starship
    tokei
    typst
    usage
    uv
    yt-dlp
    zig
    zoxide
)
set -x
mise use -g "${mise_packages[@]}"
set +x

# `home/path.sh` normally puts `mise`'s shims dir on `$PATH` (see its comment
# for why), but it isn't symlinked to `~/.path.sh` until `link.sh` runs, after
# this script, and the rest of this script calls `mise`-installed tools
# directly (`uv` below), so add it here too, same as `~/.local/bin` above.
export PATH="$HOME/.local/share/mise/shims:$PATH"

# Wire up `.pre-commit-config.yaml`'s git hook for this checkout.
# Idempotent, so safe to re-run on every `bootstrap.sh` invocation.
# Hides `core.hooksPath` from it the same way `home/functions.sh`'s `pre-commit` does,
# which `link.sh` hasn't linked into place yet, though an earlier run may have linked `~/.gitconfig`.
set -x
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
(cd "$DOTFILES_DIR" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0='' pre-commit install)
set +x

# Latest Python, via `uv` (not `mise`, which only manages `uv` itself here).
set -x
uv python install --default --upgrade
set +x

# Install Rust (`rustup`, `cargo`, `rustc`).
if ! is_command rustup; then
    set -x
    curl -fsSL https://sh.rustup.rs | sh -s -- -y
    set +x
fi
set -x
# shellcheck source=/dev/null
. ~/.cargo/env
set +x

# Install via `cargo binstall`, for tools not in `mise`'s registry and not
# on GitHub releases (`mise`'s generic `github` backend handles those).
# `package` or `package:binary`, for when the installed binary's name
# differs from the crate name (e.g. `some-crate:some-binary`).
cargo_packages=(
)
for entry in "${cargo_packages[@]}"; do
    package="${entry%%:*}"
    binary="${entry#*:}"
    if ! is_command "$binary"; then
        set -x
        cargo binstall --no-confirm "$package"
        set +x
    fi
done

# Homebrew.
if ! is_command brew; then
    set -x
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    set +x
fi
set -x
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
set +x

# Install via `brew`, for tools not in `mise`'s registry.
brew_packages=(
)
for package in "${brew_packages[@]}"; do
    if ! is_command "$package"; then
        set -x
        brew install "$package"
        set +x
    fi
done

# Install via Windows' `winget`, on WSL only, for Windows desktop apps.
# `winget list` exits nonzero when the package isn't installed.
winget_packages=(
    # T3 Code, a desktop GUI for coding agents.
    # It runs its agents inside WSL once a distro is picked in Settings → Sharing & access.
    T3Tools.T3Code
)
if [ -n "${WSL_DISTRO_NAME:-}" ]; then
    for package in "${winget_packages[@]}"; do
        if ! winget.exe list --id "$package" --exact --accept-source-agreements >/dev/null 2>&1; then
            set -x
            winget.exe install --id "$package" --exact --source winget --accept-package-agreements --accept-source-agreements
            set +x
        fi
    done
fi

# `gh` and `atuin` need interactive login, which would hang CI forever.
# GitHub Actions (and most other CI providers) set `$CI`, so skip both there;
# the tools themselves are still installed above via `mise_packages`.
if [ -z "${CI:-}" ]; then
    # `gh`
    if ! gh auth status >/dev/null 2>&1; then
        set -x
        gh auth login
        set +x
    fi

    # `atuin`
    set -x
    atuin login --username khyber
    atuin import auto
    # Not `atuin hook install claude-code`:
    # its hooks are already in the tracked `config/claude/settings.json`,
    # and installing them rewrites the command to the absolute path
    # of the current `atuin` version, which breaks once `mise` upgrades it.
    # This hook atomically edits a file that is symlinked, thus breaking the symlink.
    # But if ran as part of `. install.sh`, then `link.sh` should re-fix it.
    atuin hook install codex
    set +x
fi

# Install via `gh extension install`, for `gh` subcommands shipped as extensions.
# `owner/repo` of each extension's GitHub repo (`gh-<name>`).
gh_extensions=(
    github/gh-stack # `gh stack`
)
for extension in "${gh_extensions[@]}"; do
    if ! grep -qxF "$extension" < <(gh extension list | cut -f2); then
        set -x
        gh extension install "$extension"
        set +x
    fi
done
