#!/usr/bin/env python3
"""Check a repository's tracked text the way Skill Deck checks its own (#797).

    text_check.py [ROOT]

Five rules, the first three over the files Git tracks under ROOT (default `.`), or every file when ROOT is not
a Git repository; dot folders, `node_modules`, `vendor`, `third_party` and `.build` are left out:

- `invisible`: no text file carries an invisible or bidirectional-control character, because a
  reviewer cannot see what a tool or an agent reads. An emoji joined by a zero-width joiner to an
  emoji or a symbol (U+1F642 U+200D U+2194) passes, and so do a subdivision flag's tag characters
  (U+1F3F4 then tags).
- `links`: every relative Markdown link resolves, and so does the relative `src` or `srcset` of an
  HTML `img` or `source` element, the form a README's light and dark picture takes (workbench#2702);
  a link's `#anchor` names a heading GitHub
  generates. Repeated headings take `-1`, `-2`; a `#` line inside a fence is no heading; a `#L12`
  line anchor and an absolute or external link are not checked. In a documentation site that
  declares itself (an `astro.config.*` file beside `src/content/docs/`), a page there may link to a
  route, such as `/base/guide/` (the config's `base`) or `../guide/`: the route resolves when the
  content folder holds a page for it, and a route with no page fails, naming it (#2170).
- `contents`: a Markdown file under `docs/` (not `docs/research/`, whose dated notes are read once)
  longer than 100 lines and with two or more `##` sections starts with a Contents list (a
  `## Contents` heading, or a line that is exactly `Contents:`) linking every `##` section.

Two more rules keep a page readable where a stranger reads it (workbench#2687): the root `README.md`
and each page of a declared documentation site. In each Markdown article of a DocC catalog (any file
inside a folder whose name ends in `.docc`) only the fenced lines are measured (workbench#2694): an
article names many symbols in one sentence by design, and `TABLE_WIDTH_PX` is the width of GitHub's
README column, which a DocC page does not have.

- `width`: nothing scrolls sideways. A line inside a fence has at most `FENCE_WIDTH` characters, its
  indentation counted; a `mermaid` fence is drawn, not shown, and is not measured. A table (rows that start with `|`) needs at most `TABLE_WIDTH_PX` pixels: the
  README column of github.com in a window 1,024 px wide, measured on 2026-12-08 (838 px from 1,280 px
  up). A table's need is the sum, over its columns, of the widest piece a browser cannot break (text
  between spaces, after `<br>` or in one item of an HTML list, which also adds its 32 px indentation),
  at the measured 7.4 px a prose character, 8.4 px a code character, 11 px a code span's padding and 27 px a cell's. An image counts as nothing. A character reference
  (`&nbsp;`) counts as the one character it draws, and joins the pieces beside it; the mathematics
  expression GitHub draws as coloured text counts as that text alone (workbench#2694). The estimate ran 1% to
  10% under the eight tables measured, so a table that fails here does scroll.
- `names`: no sentence carries `NAMES_IN_SENTENCE` or more inline code spans; a list item is read
  alone and a table cell is not read. Write a short list or a two-column table.

A line `<!-- text_check: allow width: REASON -->` or `<!-- text_check: allow names: REASON -->`
directly above a fence, a table or a paragraph exempts that one block; a reason is required.

Prints `<file>:<line>: <rule>: <problem>` per hit, then exits 1 on any, 0 on none, 2 on a usage
error. Python's standard library and Git only. Copy it unchanged to `scripts/text_check.py` and run
it in the project's gate; the `text-check` rule of `check_repository_conventions.py` reads the copy.
"""
from __future__ import annotations

import posixpath
import re
import subprocess
import sys
import unicodedata
from pathlib import Path
from urllib.parse import unquote, urlsplit

SKIP_DIRS = {"node_modules", "vendor", "third_party", ".build"}
TEXT_SUFFIXES = {
    ".md", ".sh", ".py", ".yaml", ".yml", ".json", ".tsv", ".toml", ".txt", ".js", ".mjs", ".ts",
    ".tsx", ".jsx", ".css", ".html", ".swift", ".go", ".rs", ".rb", ".plist", ".xml", ".strings",
}
INVISIBLE = {
    0x00AD: "soft hyphen",
    0x180E: "Mongolian vowel separator",
    0x200B: "zero-width space",
    0x200C: "zero-width non-joiner",
    0x200D: "zero-width joiner",
    0x200E: "left-to-right mark",
    0x200F: "right-to-left mark",
    0x2060: "word joiner",
    0xFEFF: "byte order mark",
    **{code: "bidirectional control" for code in (*range(0x202A, 0x202F), *range(0x2066, 0x206A))},
    **{code: "tag character" for code in range(0xE0000, 0xE0080)},
}
CONTENTS_THRESHOLD = 100
README = "README.md"
FENCE_WIDTH = 72  # characters; 90 fit github.com's widest README column and 65 its narrowest
TABLE_WIDTH_PX = 582  # github.com's README column in a window 1,024 px wide (838 px from 1,280 px up)
PROSE_PX = 7.4  # one character of github.com's 16 px body text, averaged over a sentence
CODE_PX = 8.4  # one character of its inline code
CODE_PAD_PX = 11  # the padding of one inline code span, both sides
# What a cell draws in fewer characters than its source holds (workbench#2694).
MATH_TEXT = re.compile(r"\$\\color\{\w+\}\{\\textsf\{([^{}]*)\}\}\$")  # GitHub's coloured text: its text alone
ENTITY = re.compile(r"&(?:[A-Za-z][A-Za-z0-9]*|#[0-9]+|#[xX][0-9A-Fa-f]+);")  # a character reference: one character
CELL_PX = 27  # one table cell's padding and border
NAMES_IN_SENTENCE = 3
ALLOW = re.compile(r"^\s*<!--\s*text_check:\s*allow\s+(width|names):\s*\S.*-->\s*$")
DRAWN_FENCE = re.compile(r"^\s*(?:```|~~~)\s*mermaid\b")
TABLE_ROW = re.compile(r"^\s*\|")
DELIMITER_CELL = re.compile(r":?-+:?")
LIST_ITEM = re.compile(r"^\s*(?:[-*+]|\d+[.)])\s+")
HEADING = re.compile(r"^#{1,6}\s")
IMAGE = re.compile(r"!\[[^\]]*\]\([^)]*\)")
LINK_TEXT = re.compile(r"\[([^\]]*)\]\([^)]*\)")
LINE_BREAK = re.compile(r"<br\s*/?>|</?(?:ul|ol|li)\b[^>]*>", re.IGNORECASE)  # an HTML list draws one line an item
HTML_LIST = re.compile(r"<(?:ul|ol)\b", re.IGNORECASE)
LIST_PX = 32  # an HTML list's indentation: 2em of github.com's 16 px body text
TAG = re.compile(r"<[^>]+>")
SENTENCE_END = re.compile(r"(?<=[.!?])[*_)»]*\s+")  # a sentence may close bold, a parenthesis or a quote
SPAN_MARK = "\x00"  # stands for one inline code span while a sentence is split
FENCE = re.compile(r"^\s*(?:```|~~~)")
INLINE_LINK = re.compile(r"!?\[[^\]]*\]\(([^)]+)\)")
REFERENCE_LINK = re.compile(r"^\s*\[[^\]]+\]:\s*(\S+)")
# An HTML picture's file: `<img src="a.png">`, or `<source srcset="a.png 1x, b.png 2x">` (workbench#2702).
PICTURE_FILE = re.compile(r"""<(?:img|source)\b[^>]*?\bsrc(?P<set>set)?\s*=\s*(?P<quote>["'])(?P<value>.*?)(?P=quote)""",
                          re.IGNORECASE)
# An inline code span: a run of backticks closed by a run of the same length (CommonMark 6.1).
CODE_SPAN = re.compile(r"(?<!`)(`+)(?!`).+?(?<!`)\1(?!`)")


def tracked_files(root: Path) -> list[Path]:
    """The files Git tracks under root, or every file when root is not a work tree."""
    try:
        listed = subprocess.run(["git", "-C", str(root), "ls-files", "-z"], capture_output=True, check=False)
    except OSError:
        listed = None
    if listed is not None and listed.returncode == 0:
        names = [name for name in listed.stdout.decode("utf-8", "replace").split("\0") if name]
    else:
        names = [path.relative_to(root).as_posix() for path in root.rglob("*") if path.is_file()]
    kept = []
    for name in sorted(names):
        parts = name.split("/")
        if any(part.startswith(".") or part in SKIP_DIRS for part in parts[:-1]):
            continue
        path = root / name
        if path.is_file() and not path.is_symlink():
            kept.append(path)
    return kept


# Emoji ranges: the pictographs, the dingbats and miscellaneous symbols, and the emoji presentation selector.
EMOJI_PLANE = 0x1F000
DINGBATS = range(0x2600, 0x27C0)
EMOJI_SELECTOR = 0xFE0F
# Symbols a ZWJ sequence may join to, such as U+2194 or U+2695: So and Sm in this block.
SYMBOL_BLOCK = range(0x2000, 0x2C00)
SYMBOL_CATEGORIES = ("So", "Sm")
JOINER = 0x200D
BLACK_FLAG = 0x1F3F4
TAGS = range(0xE0020, 0xE0080)


def _is_emoji(char: str) -> bool:
    code = ord(char)
    return code >= EMOJI_PLANE or code in DINGBATS or code == EMOJI_SELECTOR


def _is_symbol(char: str) -> bool:
    """A character an emoji ZWJ sequence may join to: an emoji, or a symbol of `SYMBOL_BLOCK`."""
    return _is_emoji(char) or (ord(char) in SYMBOL_BLOCK and unicodedata.category(char) in SYMBOL_CATEGORIES)


def _in_flag_tags(line: str, index: int) -> bool:
    """Whether the tag character at `index` belongs to a subdivision flag: the black flag, then tags only."""
    start = index
    while start > 0 and ord(line[start - 1]) in TAGS:
        start -= 1
    return start > 0 and ord(line[start - 1]) == BLACK_FLAG


def check_invisible(label: str, text: str) -> list[str]:
    problems = []
    for number, line in enumerate(text.splitlines(), 1):
        for index, char in enumerate(line):
            name = INVISIBLE.get(ord(char))
            if name is None:
                continue
            if ord(char) == JOINER and 0 < index < len(line) - 1 and _is_emoji(line[index - 1]) and _is_symbol(line[index + 1]):
                continue
            if ord(char) in TAGS and _in_flag_tags(line, index):
                continue
            problems.append(f"{label}:{number}: invisible: U+{ord(char):04X} ({name}); write it as an escape if intended")
    return problems


def headings(text: str) -> list[tuple[int, str, str]]:
    """Each heading's level, text and the anchor GitHub generates for it, in document order."""
    found: list[tuple[int, str, str]] = []
    seen: dict[str, int] = {}
    fenced = False
    for line in text.splitlines():
        if FENCE.match(line):
            fenced = not fenced
            continue
        if fenced or not re.match(r"^#{1,6}\s", line):
            continue
        level = len(line) - len(line.lstrip("#"))
        title = line.lstrip("#").strip()
        raw = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", title)
        raw = re.sub(r"[`*]", "", raw)
        # Trim before removing characters: a heading that opens with an emoji keeps a leading hyphen.
        slug = re.sub(r"[^\w\- ]+", "", raw.strip().lower()).replace(" ", "-")
        if not slug:
            continue
        count = seen.get(slug, 0)
        seen[slug] = count + 1
        found.append((level, title, slug if count == 0 else f"{slug}-{count}"))
    return found


def _destinations(text: str) -> list[tuple[int, str]]:
    found: list[tuple[int, str]] = []
    fenced = False
    for number, line in enumerate(text.splitlines(), 1):
        if FENCE.match(line):
            fenced = not fenced
            continue
        if fenced:
            continue
        line = CODE_SPAN.sub("", line)
        found.extend((number, match.group(1).strip()) for match in INLINE_LINK.finditer(line))
        reference = REFERENCE_LINK.match(line)
        if reference:
            found.append((number, reference.group(1).strip()))
        for match in PICTURE_FILE.finditer(line):
            # A `srcset` lists addresses, each with an optional width or density after a space.
            values = match["value"].split(",") if match["set"] else [match["value"]]
            found.extend((number, value.split()[0]) for value in values if value.strip())
    return found


def site_content(root: Path) -> tuple[Path, str] | None:
    """A documentation site's content folder and route base, when ROOT declares one: an Astro
    config beside `src/content/docs/`. The base is the config's `base: "/x"`, else empty."""
    docs = root / "src" / "content" / "docs"
    configs = sorted(root.glob("astro.config.*"))
    if not docs.is_dir() or not configs:
        return None
    try:
        found = re.search(r"""\bbase\s*:\s*['"]([^'"]*)['"]""", configs[0].read_text(encoding="utf-8"))
    except (OSError, UnicodeError):
        found = None
    return docs, "/" + (found.group(1).strip("/") if found else "")


def route_has_page(docs: Path, route: str) -> bool:
    """Whether the content folder holds a page for ROUTE (`guide/setup`, no base, no slashes at the ends)."""
    name = posixpath.normpath(route) if route else "."
    if name == ".." or name.startswith("../"):
        return False
    stem = docs if name == "." else docs / name
    return any(candidate.is_file() for candidate in
               (stem.with_name(stem.name + ".md"), stem.with_name(stem.name + ".mdx"), stem / "index.md", stem / "index.mdx"))


def route_of(site: tuple[Path, str], path: Path, destination: str) -> str | None:
    """The route a link names from the page at PATH: a root-relative one under the site's base, or a
    relative one read from the page's own address; None when the link is no route (an asset, another site)."""
    docs, base = site
    if posixpath.splitext(destination.rstrip("/"))[1]:
        return None
    if destination.startswith("/"):
        prefix = base.rstrip("/") + "/"
        return destination[len(prefix):] if destination.startswith(prefix) else None
    page = path.relative_to(docs).with_suffix("").as_posix()
    here = posixpath.dirname(page) if page == "index" or page.endswith("/index") else page
    return posixpath.normpath(posixpath.join(here, destination))


def check_links(path: Path, label: str, text: str, anchors: dict[Path, set[str]],
                site: tuple[Path, str] | None = None) -> list[str]:
    problems = []
    in_site = site is not None and path.is_relative_to(site[0])
    for number, raw in _destinations(text):
        destination = raw[1 : raw.index(">")] if raw.startswith("<") and ">" in raw else raw.split(maxsplit=1)[0]
        parsed = urlsplit(destination)
        if not destination or parsed.scheme or parsed.netloc or (destination.startswith("/") and not in_site):
            continue
        fragment = unquote(parsed.fragment)
        target = path if not parsed.path else path.parent / unquote(parsed.path)
        if in_site and parsed.path and (destination.startswith("/") or not target.exists()):
            route = route_of(site, path, unquote(parsed.path))
            if route is None and destination.startswith("/"):
                continue  # an asset or another site's address
            if route is not None:
                if not route_has_page(site[0], route.strip("/")):
                    problems.append(f"{label}:{number}: links: route has no page: {raw}")
                continue
        if not target.exists():
            problems.append(f"{label}:{number}: links: target does not exist: {raw}")
            continue
        if not fragment or target.suffix != ".md" or re.fullmatch(r"L\d+(?:-L\d+)?", fragment):
            continue
        resolved = target.resolve()
        if resolved not in anchors:
            try:
                anchors[resolved] = {anchor for _, _, anchor in headings(resolved.read_text(encoding="utf-8"))}
            except (OSError, UnicodeError):
                continue
        if fragment.lower() not in anchors[resolved]:
            problems.append(f"{label}:{number}: links: anchor names no heading: {raw}")
    return problems


def _contents_block(lines: list[str]) -> list[str] | None:
    fenced = False
    for index, line in enumerate(lines):
        if FENCE.match(line):
            fenced = not fenced
            continue
        if fenced:
            continue
        if line.strip() == "## Contents":
            block = []
            for following in lines[index + 1 :]:
                if re.match(r"^##\s", following):
                    break
                block.append(following)
            return block
        if line.strip() == "Contents:":
            block = []
            for following in lines[index + 1 :]:
                if re.match(r"^##\s", following) or (block and not following.strip()):
                    break
                if following.strip():
                    block.append(following)
            return block
        if re.match(r"^##\s", line):
            return None
    return None


def check_contents(label: str, text: str) -> list[str]:
    lines = text.splitlines()
    if len(lines) <= CONTENTS_THRESHOLD:
        return []
    sections = [(title, anchor) for level, title, anchor in headings(text) if level == 2 and title != "Contents"]
    if len(sections) < 2:
        return []
    block = _contents_block(lines)
    if block is None:
        return [f"{label}:1: contents: {len(lines)} lines and no Contents list before the first section"]
    linked = {unquote(target).lower() for target in re.findall(r"\]\(#([^)\s]+)\)", "\n".join(block))}
    return [f"{label}:1: contents: the Contents list misses '{title}' (#{anchor})"
            for title, anchor in sections if anchor not in linked]


def _cells(row: str) -> list[str]:
    """A table row's cells: split on each `|` that no backslash escapes, the outer pipes dropped."""
    body = row.strip()
    body = body[1:-1] if body.endswith("|") and not body.endswith("\\|") and len(body) > 1 else body[1:]
    return [cell.replace("\\|", "|").strip() for cell in re.split(r"(?<!\\)\|", body)]


def _cell_px(cell: str) -> float:
    """The width a cell cannot go under: its widest piece with no space in it, in pixels."""
    widest = 0.0
    for segment in LINE_BREAK.split(LINK_TEXT.sub(r"\1", IMAGE.sub("", cell))):
        run, position = 0.0, 0
        pieces = []  # (text, whether it is inside a code span)
        for span in CODE_SPAN.finditer(segment):
            pieces += [(segment[position:span.start()], False), (span.group(0).strip("`"), True)]
            position = span.end()
        pieces.append((segment[position:], False))
        for text, code in pieces:
            if not code:
                text = ENTITY.sub("x", MATH_TEXT.sub(r"\1", text))
                text = re.sub(r"[*_~]+", "", TAG.sub("", text))
            run += CODE_PAD_PX / 2 if code else 0
            for part in re.split(r"(\s+)", text):
                if part.isspace():
                    widest, run = max(widest, run), 0.0
                else:
                    run += len(part) * (CODE_PX if code else PROSE_PX)
            run += CODE_PAD_PX / 2 if code else 0
        widest = max(widest, run)
    return widest + (LIST_PX if HTML_LIST.search(cell) else 0)


def table_px(rows: list[str]) -> int | None:
    """The pixels a table needs before it scrolls sideways, or None when ROWS is no table (no delimiter row)."""
    table = [_cells(row) for row in rows]
    if len(table) < 2 or not all(DELIMITER_CELL.fullmatch(cell) for cell in table[1]):
        return None
    columns = max(len(row) for row in table)
    widths = [0.0] * columns
    for row in table[:1] + table[2:]:
        for index, cell in enumerate(row):
            widths[index] = max(widths[index], _cell_px(cell))
    return round(sum(widths) + CELL_PX * columns)


def _names(label: str, start: int, lines: list[str]) -> list[str]:
    """The `names` problems of one paragraph or list item that starts at line START."""
    text = CODE_SPAN.sub(SPAN_MARK, "\n".join(lines))
    problems, position = [], 0
    for sentence in SENTENCE_END.split(text):
        count = sentence.count(SPAN_MARK)
        if count >= NAMES_IN_SENTENCE:
            number = start + text.count("\n", 0, text.index(sentence, position))
            problems.append(f"{label}:{number}: names: a sentence carries {count} inline code names, "
                            f"{NAMES_IN_SENTENCE} or more; write a short list or a two-column table")
        position += len(sentence)
    return problems


def check_readable(label: str, text: str, fences_only: bool = False) -> list[str]:
    """The `width` and `names` rules over one page (workbench#2687); with FENCES_ONLY, its fenced lines alone."""
    problems: list[str] = []
    lines = text.splitlines()
    fenced = False
    allowed = ""  # the rule the comment on the line above exempts
    skip_fence = False
    block: list[str] = []
    block_start = 0
    block_allowed = False
    table: list[str] = []
    table_start = 0
    table_allowed = False

    def end_block() -> None:
        nonlocal block
        if block and not fences_only and not block_allowed:
            problems.extend(_names(label, block_start, block))
        block = []

    def end_table() -> None:
        nonlocal table
        need = None if fences_only or table_allowed or not table else table_px(table)
        if need is not None and need > TABLE_WIDTH_PX:
            problems.append(f"{label}:{table_start}: width: the table needs about {need} px, over {TABLE_WIDTH_PX}; "
                            "use fewer columns, stack values with <br>, or split it")
        table = []

    for number, line in enumerate(lines, 1):
        above, allowed = allowed, ""
        if FENCE.match(line):
            end_block()
            end_table()
            fenced = not fenced
            skip_fence = fenced and (above == "width" or bool(DRAWN_FENCE.match(line)))
            continue
        if fenced:
            if len(line) > FENCE_WIDTH and not skip_fence:
                problems.append(f"{label}:{number}: width: a fenced line has {len(line)} characters, over {FENCE_WIDTH}; "
                                "break it, one argument per line")
            continue
        found = ALLOW.match(line)
        if found:
            end_block()
            end_table()
            allowed = found.group(1)
            continue
        if TABLE_ROW.match(line):
            end_block()
            if not table:
                table_start, table_allowed = number, above == "width"
            table.append(line)
            continue
        end_table()
        if not line.strip() or HEADING.match(line):
            end_block()
            continue
        if LIST_ITEM.match(line) or not block:
            end_block()
            block_start, block_allowed = number, above == "names"
        block.append(line)
    end_block()
    end_table()
    return problems


def check(root: Path) -> list[str]:
    problems: list[str] = []
    anchors: dict[Path, set[str]] = {}
    site = site_content(root)
    for path in tracked_files(root):
        if path.suffix not in TEXT_SUFFIXES:
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeError):
            continue
        label = path.relative_to(root).as_posix()
        problems.extend(check_invisible(label, text))
        if path.suffix == ".md":
            problems.extend(check_links(path, label, text, anchors, site))
            if label.startswith("docs/") and not label.startswith("docs/research/"):
                problems.extend(check_contents(label, text))
            if label == README or (site is not None and path.is_relative_to(site[0])):
                problems.extend(check_readable(label, text))
            elif any(part.endswith(".docc") for part in path.relative_to(root).parts[:-1]):
                problems.extend(check_readable(label, text, fences_only=True))
    return problems


def main(argv: list[str]) -> int:
    if len(argv) > 1 or (argv and argv[0].startswith("-")):
        print("usage: text_check.py [ROOT]", file=sys.stderr)
        return 2
    root = Path(argv[0] if argv else ".")
    if not root.is_dir():
        print(f"text_check.py: not a directory: {root}", file=sys.stderr)
        return 2
    problems = check(root.resolve())
    for problem in problems:
        print(problem)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
