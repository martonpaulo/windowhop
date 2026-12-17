#!/usr/bin/env python3
"""A Swift package's layers, read from `Package.swift` and the imports, without SwiftPM (#2659).

    swift_layers.py [--root DIR] [--config FILE]

The module layout of `bench-project-standards`' swift-modules.md, checked:

- W1, wrong edge: a target depends on a package target whose layer its own layer may not reach.
- W2, framework import: a file of a target imports a module its layer forbids (AppKit in a Logic module),
  an import under `#if` included.
- W3, unused dependency: a target declares a dependency that none of its own files imports; it builds and
  links for nothing, and the compiler never reports it (Panoram's app_layers.py L4).
- W4, test reach: a test target depends on an adapter target other than the one it tests, `<Name>Tests`
  testing `<Name>`; tests use fakes (Panoram's L5).

`--root` holds `Package.swift` (default: the current folder). The rules live in `swift_layers.json`
beside this script (or `--config`), so the script is copied unchanged:

    {"layers": [{"name": "model", "targets": ["*Model"], "may_depend_on": [],
                 "forbidden_imports": ["AppKit", "UIKit", "SwiftUI"]},
                {"name": "logic", "targets": ["*Logic", "*Kit"], "may_depend_on": ["model", "logic"],
                 "forbidden_imports": ["AppKit", "UIKit", "SwiftUI"]},
                {"name": "adapter", "targets": ["*Adapter"], "may_depend_on": ["model", "logic"]},
                {"name": "ui", "targets": ["*UI"], "may_depend_on": ["model", "logic", "ui"]},
                {"name": "app", "targets": ["MyApp"], "may_depend_on": ["model", "logic", "adapter", "ui"]}],
     "adapters": ["adapter"],
     "helpers": {"uiModule": "target", "libraryModule": "target", "moduleTests": "test"},
     "allowed": [["W3", "MyApp", "Sparkle", "linked for its updater bundle, imported by no file"]]}

A target's layer is the first layer one of whose `targets` globs matches its name; a target with no layer
takes no W1 or W2, and a dependency outside the package (a product) takes no W1. `helpers` names the
manifest's own functions that return a target (`uiModule(name: …)`), with the kind each returns. An
`allowed` entry is `[rule, target, other, reason]` and only shrinks: an entry no finding matches fails, so
the list is lowered in the change that fixes the finding.

Prints one `W<n>\t<target>\t<other>\t<why>` line per finding (`stale` for an unused `allowed` entry).

Exit: 0 no finding, 1 a finding, 2 when `Package.swift` or the rules cannot be read or on a usage error,
never 0 on input it could not read. Python's standard library only. Adapted from Panoram's clients/macos/scripts/app_layers.py (the
owner's own code), whose rules name Panoram's own targets.

shortcut: the manifest is read with regular expressions and bracket matching, not by SwiftPM
(`swift package describe` needs every dependency resolved and fails on macOS-only targets on Linux), so a
target built by a loop or a computed name is not seen; upgrade to `swift package dump-package` when a
manifest needs it.
"""
from __future__ import annotations

import argparse
import fnmatch
import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

CONFIG = "swift_layers.json"
MANIFEST = "Package.swift"
CALLS = {"target": "target", "executableTarget": "target", "testTarget": "test"}
# Every form Swift accepts: an indented import, an access level, an attribute (`@testable`), a kind
# (`import struct Foundation.URL`). Panoram's clients/macos/scripts/imports.py.
IMPORT = re.compile(
    r"^[ \t]*(?:@[A-Za-z_]+(?:\([^)]*\))?[ \t]+)*"
    r"(?:(?:public|package|internal|fileprivate|private)[ \t]+)?import[ \t]+"
    r"(?:(?:struct|class|enum|protocol|func|var|let|typealias)[ \t]+)?([A-Za-z_][A-Za-z0-9_]*)",
    re.MULTILINE,
)
LINE_COMMENT = re.compile(r'^\s*//.*$|(?<=\s)//[^"\n]*$', re.MULTILINE)
NAME = re.compile(r'\bname:\s*"([^"]+)"')
PATH = re.compile(r'\bpath:\s*"([^"]+)"')
# What a dependency list holds that is no target name: a product's package, a condition's traits.
NOT_A_NAME = re.compile(r'\bpackage:\s*"[^"]*"|\btraits:\s*\[[^\]]*\]')
QUOTED = re.compile(r'"([^"]+)"')
# An `allowed` entry's fields, in order.
ENTRY = ("rule", "target", "other", "reason")


class Unreadable(Exception):
    """Input the check cannot read: exit 2."""


@dataclass
class Target:
    name: str
    kind: str
    path: str
    dependencies: list[str] = field(default_factory=list)
    imports: dict[str, list[str]] = field(default_factory=dict)  # module -> files that import it


def closing(text: str, start: int, open_char: str, close_char: str) -> int:
    """The index just past the bracket that closes the one at `start`, skipping string literals."""
    depth = 0
    index = start
    while index < len(text):
        char = text[index]
        if char == '"':
            index = text.index('"', index + 1) if '"' in text[index + 1:] else len(text)
        elif char == open_char:
            depth += 1
        elif char == close_char:
            depth -= 1
            if depth == 0:
                return index + 1
        index += 1
    raise Unreadable(f"{MANIFEST}: an unclosed {open_char!r} at offset {start}")


def targets_of(manifest: str, helpers: dict[str, str]) -> list[Target]:
    """Every target call and helper call in the manifest, in order."""
    text = LINE_COMMENT.sub("", manifest)
    kinds = {f".{call}": kind for call, kind in CALLS.items()}
    kinds.update(helpers)
    call = re.compile(r"(?<![\w.])(" + "|".join(re.escape(name) for name in sorted(kinds, key=len, reverse=True))
                      + r")\s*\(")
    found = []
    end = 0
    for match in call.finditer(text):
        if match.start() < end:
            continue  # inside a target's call: a dependency's `.target(name: "X")`
        body = text[match.end() - 1:closing(text, match.end() - 1, "(", ")")]
        name = NAME.search(body)
        if not name:
            continue  # a helper's own definition, `func uiModule(name: String, …)`
        end = match.end() - 1 + len(body)
        kind = kinds[match.group(1)]
        dependencies: list[str] = []
        listed = re.search(r"\bdependencies:\s*\[", body)
        if listed:
            start = listed.end() - 1
            names = NOT_A_NAME.sub("", body[start:closing(body, start, "[", "]")])
            dependencies = list(dict.fromkeys(QUOTED.findall(names)))
        path = PATH.search(body)
        default = f"{'Tests' if kind == 'test' else 'Sources'}/{name.group(1)}"
        found.append(Target(name.group(1), kind, path.group(1) if path else default, dependencies))
    return found


def read_imports(root: Path, targets: list[Target]) -> None:
    """Each target's imports, from its own Swift files: a deeper target's folder belongs to that target."""
    folders = {target.name: (root / target.path).resolve() for target in targets}
    for target in targets:
        own = folders[target.name]
        deeper = [folder for name, folder in folders.items()
                  if name != target.name and folder != own and own in folder.parents]
        for file in sorted(own.rglob("*.swift")) if own.is_dir() else []:
            if any(folder in file.parents for folder in deeper):
                continue
            relative = file.relative_to(root.resolve()).as_posix()
            for module in IMPORT.findall(LINE_COMMENT.sub("", file.read_text(encoding="utf-8", errors="replace"))):
                target.imports.setdefault(module, []).append(relative)


def load_config(path: Path) -> dict:
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise Unreadable(f"{path}: {error}") from error
    layers = config.get("layers")
    if not isinstance(layers, list) or not all(isinstance(layer, dict) and "name" in layer for layer in layers):
        raise Unreadable(f"{path}: `layers` is a list of objects, each with a `name`")
    allowed = config.get("allowed", [])
    if not all(isinstance(entry, list) and len(entry) == len(ENTRY) for entry in allowed):
        raise Unreadable(f"{path}: each `allowed` entry is [rule, target, other, reason]")
    return config


def layer_of(name: str, layers: list[dict]) -> dict | None:
    return next((layer for layer in layers if any(fnmatch.fnmatchcase(name, glob) for glob in layer.get("targets", []))),
                None)


def findings(targets: list[Target], config: dict) -> list[tuple[str, str, str, str]]:
    layers = config["layers"]
    adapters = set(config.get("adapters", []))
    by_name = {target.name: target for target in targets}
    found = []
    for target in targets:
        layer = layer_of(target.name, layers) if target.kind != "test" else None
        for dependency in target.dependencies:
            other = layer_of(dependency, layers) if dependency in by_name else None
            if layer and other and other["name"] not in layer.get("may_depend_on", []):
                found.append(("W1", target.name, dependency,
                              f"layer {layer['name']} may not depend on layer {other['name']}"))
            if dependency not in target.imports:
                found.append(("W3", target.name, dependency, "declared in Package.swift, imported by no file of it"))
            if (target.kind == "test" and other and other["name"] in adapters
                    and target.name != f"{dependency}Tests"):
                found.append(("W4", target.name, dependency, "a test target reaches an adapter it does not test"))
        for module in (layer or {}).get("forbidden_imports", []):
            for file in target.imports.get(module, []):
                found.append(("W2", target.name, module, f"{file}: layer {layer['name']} imports no {module}"))
    return found


def check(root: Path, config_path: Path) -> list[str]:
    manifest = root / MANIFEST
    try:
        text = manifest.read_text(encoding="utf-8")
    except OSError as error:
        raise Unreadable(f"{manifest}: {error}") from error
    config = load_config(config_path)
    targets = targets_of(text, config.get("helpers", {}))
    if not targets:
        raise Unreadable(f"{manifest}: no target found")
    read_imports(root, targets)
    lines = []
    allowed = {(rule, target, other) for rule, target, other, _reason in config.get("allowed", [])}
    seen = set()
    for rule, target, other, why in findings(targets, config):
        if (rule, target, other) in allowed:
            seen.add((rule, target, other))
            continue
        lines.append(f"{rule}\t{target}\t{other}\t{why}")
    for rule, target, other in sorted(allowed - seen):
        lines.append(f"stale\t{target}\t{other}\t{rule} no longer fires: remove it from `allowed`")
    return lines


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--config", type=Path, default=Path(__file__).resolve().parent / CONFIG)
    args = parser.parse_args(argv)
    try:
        lines = check(args.root, args.config)
    except Unreadable as error:
        print(f"swift_layers: cannot read {error}", file=sys.stderr)
        return 2
    for line in lines:
        print(line)
    return 1 if lines else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
