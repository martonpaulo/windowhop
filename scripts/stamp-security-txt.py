#!/usr/bin/env python3
"""Add the Expires line to a staged site's /.well-known/security.txt (RFC 9116, #190).

The committed file holds Contact, Policy and Canonical but no Expires: a fixed date would
go stale between deploys. The deploy runs this on its staged copy, at least weekly, so the
live file always expires DAYS days after the last deploy (RFC 9116 asks for less than a year).

usage: scripts/stamp-security-txt.py <site dir> [--now YYYY-MM-DDTHH:MM:SSZ]
"""
import argparse
import datetime
import pathlib
import sys

DAYS = 180
REQUIRED = ("Contact:", "Policy:", "Canonical:")


def stamp(text: str, now: datetime.datetime) -> str:
    lines = text.splitlines()
    fields = [line.split(":", 1)[0] + ":" for line in lines if line and not line.startswith("#")]
    missing = [name for name in REQUIRED if name not in fields]
    if missing:
        raise ValueError(f"security.txt lacks {', '.join(missing)}")
    if "Expires:" in fields:
        raise ValueError("security.txt already has Expires; only the deploy writes it")
    expires = (now + datetime.timedelta(days=DAYS)).strftime("%Y-%m-%dT%H:%M:%SZ")
    return "\n".join(lines + [f"Expires: {expires}"]) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("site")
    parser.add_argument("--now", help="the deploy time, for tests")
    args = parser.parse_args()
    now = (
        datetime.datetime.strptime(args.now, "%Y-%m-%dT%H:%M:%SZ")
        if args.now
        else datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None, microsecond=0)
    )
    path = pathlib.Path(args.site) / ".well-known" / "security.txt"
    try:
        path.write_text(stamp(path.read_text(), now))
    except (OSError, ValueError) as error:
        print(f"stamp-security-txt: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
