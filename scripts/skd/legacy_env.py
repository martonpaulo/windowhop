#!/usr/bin/env python3
"""The old `SKD_*` spelling of each variable set outside this tree, read until #705's P9 (#705).

  legacy_env.py names

Every `SKD_*` variable is `BENCH_*` now. Only the names something outside the tree sets (the owner's
shell, a command typed by an agent, a LaunchAgent, an old `bench sync` that re-execs the new one) are
also read under their old name, and this table is the one list of them. `get(new)` reads the new name,
else the old one; `apply(environ)` copies each set old name to its new one when the new one is unset and
removes the old one, so a child process sees one spelling. `names` prints `OLD NEW` per line.
The shell's `bench_env` (`scripts/bench/core.sh`) keeps a copy of the names, so it starts no
Python. A reader that cannot import the table keeps its own fallback, `${BENCH_X:-${SKD_X:-}}`:
the hook switch in `settings_hooks.py`, `heavy.sh`, `bench`'s verbosity and `projects_root.mjs`; `tests/test_legacy_env.py` holds each
of them to this table.

P9 empties `OLD` once `bench doctor`'s shim row names no old spelling.

Exit status: 0 printed, 2 usage error.
"""
from __future__ import annotations

import os
import sys
from collections.abc import MutableMapping

# The new name and the old one it replaced (#705's Plan, «Read-both variables»).
OLD = {
    "BENCH_ALLOW_RAW": "SKD_ALLOW_RAW",
    "BENCH_HOOKS": "SKD_HOOKS",
    "BENCH_YES": "SKD_YES",
    "BENCH_VERBOSE": "SKD_VERBOSE",
    "BENCH_REEXEC_HEAD": "SKD_REEXEC_HEAD",
    "BENCH_REEXEC_STATE": "SKD_REEXEC_STATE",
    "BENCH_HEAVY_DIR": "SKD_HEAVY_DIR",
    "BENCH_PRESENCE_DIR": "SKD_PRESENCE_DIR",
    "BENCH_INBOX_DIR": "SKD_INBOX_DIR",
    "BENCH_PROJECTS_ROOT": "SKD_PROJECTS_ROOT",
    "BENCH_INSTALL_ROOT": "SKD_INSTALL_ROOT",
    "BENCH_TOPGRADE": "SKD_TOPGRADE",
}


def spellings(name: str) -> tuple[str, ...]:
    """The name, then its old spelling when it has one."""
    return (name, OLD[name]) if name in OLD else (name,)


def get(name: str, default: str | None = None, environ: MutableMapping[str, str] | None = None) -> str | None:
    """The value of the new name when set and not empty, else of its old name, else `default`."""
    environ = os.environ if environ is None else environ
    for spelling in spellings(name):
        if environ.get(spelling):
            return environ[spelling]
    return default


def apply(environ: MutableMapping[str, str] | None = None) -> None:
    """Move each set old name to its new one, unless the new one is set; the old one is removed."""
    environ = os.environ if environ is None else environ
    for new, old in OLD.items():
        if old in environ:
            value = environ.pop(old)
            if not environ.get(new):
                environ[new] = value


def main(argv: list[str]) -> int:
    if argv != ["names"]:
        print(__doc__.strip().splitlines()[2].strip(), file=sys.stderr)
        return 2
    for new, old in OLD.items():
        print(old, new)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
