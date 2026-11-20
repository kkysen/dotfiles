#!/usr/bin/env bash
# Open each URL given in the Windows default browser, from WSL.
#
# `$BROWSER` points here, so Python's `webbrowser`, `gh`, and others open links in Chrome on Windows.
# `$BROWSER` has to name a single program:
# Python runs a value like `cmd.exe /c start chrome` as one file name, which doesn't exist.
# And `cmd.exe` would split the URL at each `&` anyway, cutting off sign-in links.
# `url.dll`'s `FileProtocolHandler` hands the URL to the default browser as is.

set -euo pipefail

for url in "$@"; do
    rundll32.exe url.dll,FileProtocolHandler "$url"
done
