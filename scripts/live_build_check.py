#!/usr/bin/env python3
"""Confirm the live site serves the build of the deployed commit (#753).

    live_build_check.py URL SHA [--timeout SECONDS] [--interval SECONDS] [--header-env NAME=VARIABLE]...

The build writes the commit into `/build.txt`, the one place every site publishes it (#2724), and the
deploy job's last step runs this against that URL; a URL of another path is refused. It fetches the URL
with a cache-busting query, passes when the body contains SHA, and retries until the deadline,
because a publication is not instant. Each `--header-env NAME=VARIABLE` sends header NAME with the
value of environment variable VARIABLE, for a page behind a login such as Cloudflare Access (#2204);
a value is never printed, and an empty or unset variable is a usage error that names it.
Exit 0 when the site serves SHA, 1 when the deadline passes with another build, 2 on a usage error
or a value that is not a commit SHA. Copy it unchanged into a project, as the bench-setup skill's
references/ci-pipelines.md says. Standard library only.
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

FETCH_TIMEOUT = 30  # seconds for one request
DEFAULT_TIMEOUT = 600.0  # seconds to keep trying
DEFAULT_INTERVAL = 15.0  # seconds between attempts
SHA = re.compile(r"[0-9a-f]{7,40}")
HEADER_NAME = re.compile(r"[!#$%&'*+.^_`|~0-9A-Za-z-]+")  # an RFC 9110 token
BUILD_FILE = "/build.txt"  # at the site's root, or under a private page's /<id>/
VARIABLE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


def env_headers(pairs: list[str], environ) -> dict[str, str]:
    """{header: value} from NAME=VARIABLE pairs, each value read from `environ`. A malformed pair, an empty or
    unset variable, or a value with a line break raises ValueError naming the header and the variable, never
    the value."""
    headers = {}
    for pair in pairs:
        name, sep, variable = pair.partition("=")
        if not sep or not HEADER_NAME.fullmatch(name) or not VARIABLE.fullmatch(variable):
            raise ValueError(f"--header-env takes NAME=VARIABLE, a header name and an environment variable: {pair!r}")
        value = environ.get(variable, "")
        if not value:
            raise ValueError(f"--header-env {name}: environment variable {variable} is empty or unset")
        if "\r" in value or "\n" in value:
            raise ValueError(f"--header-env {name}: environment variable {variable} holds a line break")
        headers[name] = value
    return headers


def busted(url: str, sha: str, attempt: int) -> str:
    """The URL with a query a cache has never seen, so a CDN cannot answer with the old build."""
    parts = urllib.parse.urlsplit(url)
    query = urllib.parse.parse_qsl(parts.query, keep_blank_values=True)
    query.append(("live-build-check", f"{sha}-{attempt}"))
    return urllib.parse.urlunsplit(parts._replace(query=urllib.parse.urlencode(query)))


def fetch(url: str, extra: dict[str, str] | None = None) -> tuple[str, str]:
    """(status, body); an HTTP or network failure is a status, not a crash. `extra` headers go over the defaults."""
    headers = {"Cache-Control": "no-cache", "User-Agent": "live-build-check/1", **(extra or {})}
    request = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=FETCH_TIMEOUT) as response:
            return str(response.status), response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as exc:
        return f"HTTP {exc.code}", ""
    except (urllib.error.URLError, OSError) as exc:
        return f"error: {getattr(exc, 'reason', exc)}", ""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("url", help="the live /build.txt, http or https")
    parser.add_argument("sha", help="the deployed commit, 7 to 40 hexadecimal characters")
    parser.add_argument("--timeout", type=float, default=DEFAULT_TIMEOUT, help="seconds to keep trying (default 600)")
    parser.add_argument("--interval", type=float, default=DEFAULT_INTERVAL, help="seconds between attempts (default 15)")
    parser.add_argument("--header-env", action="append", default=[], metavar="NAME=VARIABLE",
                        help="send header NAME with the value of environment variable VARIABLE; repeatable")
    args = parser.parse_args(argv)
    try:
        extra = env_headers(args.header_env, os.environ)
    except ValueError as error:
        parser.error(str(error))
    sha = args.sha.strip().lower()
    if not SHA.fullmatch(sha):
        parser.error(f"not a commit SHA: {args.sha!r}")
    if urllib.parse.urlsplit(args.url).scheme not in {"http", "https"}:
        parser.error(f"not an http or https URL: {args.url!r}")
    if not urllib.parse.urlsplit(args.url).path.endswith(BUILD_FILE):
        parser.error(f"not a {BUILD_FILE} URL: {args.url!r}; every site publishes its commit there and nowhere else")
    if args.timeout < 0 or args.interval <= 0:
        parser.error("--timeout must be 0 or more and --interval more than 0")
    deadline = time.monotonic() + args.timeout
    attempt = 0
    while True:
        attempt += 1
        status, body = fetch(busted(args.url, sha, attempt), extra)
        if sha in body.lower():
            print(f"live: {args.url} serves {sha} (attempt {attempt})")
            return 0
        if time.monotonic() + args.interval > deadline:
            print(f"live: {args.url} does not serve {sha} after {attempt} attempt(s); last status {status}")
            return 1
        time.sleep(args.interval)


if __name__ == "__main__":
    sys.exit(main())
