#!/usr/bin/env python3
"""Check a README header in the repository's own CI, without Workbench and with no secret (#3140).

    header_check.py [--root DIR]

Copied unchanged from Workbench's bench-setup assets to a repository's scripts/. Workbench's
readme_header.py `write` draws the header from product.json and records docs/readme/header/sums.json; this
check compares that record with the files now in the repository:

- product.json, so a changed record fails until `readme_header.py write` runs again;
- the README's part between the two marker lines the record names, so a hand edit fails;
- each picture of docs/readme/header/, so a changed, missing or stray picture fails.

Exit 0 fine, or no sums.json and no header marker; 1 a difference; 2 an unreadable record.
Python's standard library only.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

FOLDER = Path("docs/readme/header")
SUMS = FOLDER / "sums.json"
RECORD, README = Path("product.json"), Path("README.md")
RUN = "run readme_header.py write"


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def block(text: str, start: str, end: str) -> str | None:
    """The README from `start` to `end`, both included; None unless each is there once, in this order."""
    if text.count(start) != 1 or text.count(end) != 1 or text.index(start) > text.index(end):
        return None
    return text[text.index(start):text.index(end) + len(end)]


def findings(root: Path) -> list[str]:
    sums = json.loads((root / SUMS).read_text(encoding="utf-8"))
    found = []
    if not (root / RECORD).is_file() or digest((root / RECORD).read_bytes()) != sums["product"]:
        found.append(f"{RECORD}: changed since the header was drawn; {RUN}")
    text = (root / README).read_text(encoding="utf-8") if (root / README).is_file() else ""
    part = block(text, sums["start"], sums["end"])
    if part is None:
        found.append(f"{README}: the two header marker lines are not there, each once")
    elif digest(part.encode()) != sums["block"]:
        found.append(f"{README}: the header was edited by hand; {RUN}")
    folder = root / FOLDER
    here = {path.relative_to(folder).as_posix() for path in folder.rglob("*") if path.is_file()}
    for name, wanted in sorted(sums["pictures"].items()):
        if name not in here:
            found.append(f"{FOLDER / name}: missing; {RUN}")
        elif digest((folder / name).read_bytes()) != wanted:
            found.append(f"{FOLDER / name}: changed by hand; {RUN}")
    found += [f"{FOLDER / name}: the header has no such file; {RUN}" for name in sorted(here - set(sums["pictures"]) - set(sums["kept"]))]
    return found


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=Path("."), help="the repository (default: this folder)")
    root = parser.parse_args(argv).root
    if not (root / SUMS).is_file():
        readme = (root / README).read_text(encoding="utf-8") if (root / README).is_file() else ""
        if "<!-- header:start" in readme:
            print(f"header_check: {SUMS} is missing; {RUN}", file=sys.stderr)
            return 1
        print("no header")
        return 0
    try:
        found = findings(root)
    except (OSError, ValueError, KeyError, AttributeError) as error:
        print(f"header_check: {SUMS}: {error}", file=sys.stderr)
        return 2
    print("\n".join(found) or "ok")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
