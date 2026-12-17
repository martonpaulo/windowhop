#!/usr/bin/env python3
"""Fixtures for the check of a rendered release-notes page (#150).

They run the real check on fixed strings, so the real CHANGELOG.md never shapes the result.
The renderer is Workbench's shared copy, whose own suite owns its Markdown (#134). The last
line is the summary validate.sh prints.
"""

import importlib.util
import pathlib
import sys

sys.dont_write_bytecode = True
SCRIPTS = pathlib.Path(__file__).resolve().parent.parent


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), SCRIPTS / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


html_check = load("release_notes_html_check")
passed = failed = 0


def check(name, actual, expected):
    global passed, failed
    if actual == expected:
        passed += 1
    else:
        failed += 1
        print(f"FAIL: {name}\n  expected: {expected}\n  actual:   {actual}", file=sys.stderr)


# --- rendered page check (#150) ----------------------------------------------------------------
# The garbled markup the old renderer wrote for the 2.4.0 entry fails; the fixed output passes.
check("the old renderer's 2.4.0 output fails the page check",
      len(html_check.page_problems("<li><strong>`<code> </code> `<code> moves back</strong>: x </code>"
                                   "<code> </code> `` selects</li>")) > 0, True)
check("the fixed 2.4.0 output passes the page check",
      html_check.page_problems("<li><strong><kbd>`</kbd> moves back</strong>: <kbd>`</kbd> selects</li>"), [])
check("a stray backtick outside code fails", len(html_check.page_problems("<p>a ` b</p>")), 1)

print(f"site text: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
