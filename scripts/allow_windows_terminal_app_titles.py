#!/usr/bin/env -S uv run --script
# /// script
# dependencies = []
# ///
"""
Let apps set Windows Terminal tab titles in WSL profiles.

The profile Windows Terminal generates for each WSL distro (as a "fragment")
sets `suppressApplicationTitle`, leaving every tab titled with the distro's name,
and `config/claude/focus-windows-terminal-tab.ps1` finds a session's tab by its title.

Windows Terminal rewrites its own `settings.json`, so patch that one setting
rather than linking the whole file:
a user profile with the same `guid` overrides the fragment's settings,
so set it to false there, adding that profile if there isn't one yet.

Usage: `allow_windows_terminal_app_titles.py <settings.json> <fragments dir>`
"""

import json
import sys
from pathlib import Path


def main() -> None:
    settings_path = Path(sys.argv[1])
    fragments_dir = Path(sys.argv[2])

    # The fragment profiles that suppress app titles.
    guids = []
    for fragment in sorted(fragments_dir.glob("*.json")):
        for profile in json.loads(fragment.read_text(encoding="utf-8")).get("profiles", []):
            if profile.get("guid") and profile.get("suppressApplicationTitle"):
                guids.append(profile["guid"])

    try:
        settings = json.loads(settings_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        # Comments or trailing commas, which Windows Terminal allows but `json` doesn't.
        print(f"Not plain JSON, so set `suppressApplicationTitle` to false by hand: {settings_path}")
        return
    profiles = settings.setdefault("profiles", {})
    if isinstance(profiles, list):
        profiles = settings["profiles"] = {"list": profiles}
    profile_list = profiles.setdefault("list", [])

    changed = False
    for guid in guids:
        profile = next((p for p in profile_list if p.get("guid") == guid), None)
        if profile is None:
            profile = {"guid": guid}
            profile_list.append(profile)
        if profile.get("suppressApplicationTitle") is not False:
            profile["suppressApplicationTitle"] = False
            changed = True

    if changed:
        print(f"Setting `suppressApplicationTitle` to false for WSL profiles in {settings_path}")
        settings_path.write_text(json.dumps(settings, indent=4, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
