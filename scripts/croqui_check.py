#!/usr/bin/env python3
"""Run the design checks of croqui-code, the public plugin that owns the rules, at one recorded version.

Text width, one-sided borders and the scrollbar's space are checked by the two programs of
https://github.com/martonpaulo/croqui (folder `code/`). This file holds no rule: it finds the
programs at VERSION, runs one and returns its exit code (workbench#2942).

    python3 croqui_check.py PATH [PATH ...]         the styles and markup (styles.mjs)
    python3 croqui_check.py --pages ADDRESS [...]   rendered pages in headless Chrome (pages.mjs)

Exit 0: nothing found. 1: something found. 2: the check did not run, with the reason.

The programs come from the installed plugin at exactly VERSION, else from a checkout of the release
tag kept in `~/.cache/croqui-code/`, whose commit must be COMMIT. Both need Node 22 or newer. The
style check reads `croqui.json` at the repository root, which must turn `scrollbar-gutter` on:

    { "rules": { "loose-color": "off", "scrollbar-gutter": "on" } }
"""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

VERSION = "0.4.0"
COMMIT = "e809b28245bcec163623fd95a60b8137acb81a40"
SOURCE = "https://github.com/martonpaulo/croqui"
SETTINGS = '{ "rules": { "loose-color": "off", "scrollbar-gutter": "on" } }'


class NotRun(Exception):
    """The check could not run; the message says why and what to do."""


def git(*args: str) -> str:
    result = subprocess.run(["git", *args], capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise NotRun(f"croqui-code {VERSION} is not installed and its download failed: {result.stderr.strip()}")
    return result.stdout.strip()


def programs() -> Path:
    """The folder of styles.mjs and pages.mjs at VERSION, downloaded once when the plugin is not here."""
    installed = Path.home() / ".claude" / "plugins" / "cache" / "croqui" / "croqui-code" / VERSION / "scripts"
    if (installed / "styles.mjs").is_file():
        return installed
    kept = Path.home() / ".cache" / "croqui-code" / COMMIT
    if not (kept / "code" / "scripts" / "styles.mjs").is_file():
        kept.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=kept.parent) as folder:
            fresh = Path(folder) / "croqui"
            git("clone", "--quiet", "--depth", "1", "--branch", f"croqui-code--v{VERSION}", SOURCE, str(fresh))
            found = git("-C", str(fresh), "rev-parse", "HEAD")
            if found != COMMIT:
                raise NotRun(f"the tag croqui-code--v{VERSION} is at {found}, not the recorded {COMMIT}")
            try:
                fresh.rename(kept)
            except OSError:  # another check finished the same download first
                if not (kept / "code" / "scripts" / "styles.mjs").is_file():
                    raise
    return kept / "code" / "scripts"


def check_settings() -> None:
    """A repository without the setting would pass with the scrollbar rule off, so it refuses."""
    try:
        rules = json.loads(Path("croqui.json").read_text(encoding="utf-8")).get("rules", {})
    except FileNotFoundError:
        raise NotRun(f"croqui.json is missing at the repository root; write {SETTINGS}") from None
    except (ValueError, AttributeError) as error:
        raise NotRun(f"croqui.json is not valid: {error}") from None
    if "scrollbar-gutter" not in rules:
        raise NotRun('croqui.json does not decide "scrollbar-gutter"; set it to "on", or "off" with a recorded reason')


def main(argv: list[str]) -> int:
    pages = argv[:1] == ["--pages"]
    targets = argv[1:] if pages else argv
    if not targets or (not pages and any(arg.startswith("-") for arg in targets)):
        print("usage: croqui_check.py PATH [PATH ...] | --pages ADDRESS [ADDRESS ...]", file=sys.stderr)
        return 2
    try:
        node = shutil.which("node")
        if not node:
            raise NotRun("Node 22 or newer is needed, and no node is on PATH")
        if not pages:
            check_settings()
        command = ["pages.mjs"] if pages else ["styles.mjs", "--all"]
        return subprocess.run([node, str(programs() / command[0]), *command[1:], *targets], check=False).returncode
    except (NotRun, OSError) as error:
        print(f"croqui_check: not run: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
