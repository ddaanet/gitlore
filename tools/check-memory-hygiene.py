#!/usr/bin/env python3
"""Hygiene gate over the memory store and the surfaces that cite it.

Six checks, split by how much the gate can prove. A *blocking* check has a
pattern with no legitimate reading; a *warning* check has real recall and a
false-positive rate too high to stop a commit on — `here` and `now` are
anaphoric far more often than deictic, and a dangling `[[link]]` is a
write-it-later marker as often as a dead cross-boundary one.

Prose checks read the file with fenced blocks and inline code spans blanked
out: a fact quoting `No agent named 'X' is currently addressable` is citing an
error string, not writing from its own present. The reference checks read the
file raw, because a stale memory path's natural habitat *is* a code span.

A line carrying `<!-- hygiene-ok -->` is exempt from every check. It exists for
the guide files that must quote the vocabulary they forbid.

Python, not shell, for one reason the sweep plan makes non-negotiable: the
frontmatter is parsed with a real YAML parser. A regex for `name:` is the
defect this gate exists to catch, and reproducing it here would be absurd.
"""

from __future__ import annotations

import argparse
import os
import re
import sys

import yaml

from check_common import CODE_SPAN, FENCE, SUPPRESS, git_toplevel, read_text

# The literal has to appear somewhere for the check to exist at all; this file
# is not a memory file, so it is the right place for it to live.
GIVEN_NAME = "David"

# Directories whose citations are records rather than instructions. `tests/`
# names `memory/notes.md` and `memory/a.md` by the hundred as fixtures;
# `plans/` is dated history and cites the pre-rename names because those
# were the names at the time. `plugin-dev/` is a vendored subtree. None of them route a live agent anywhere.
REFERENCE_SCAN_EXCLUDES = ("tests", "plans", "docs", "plugin-dev", ".git")

# Where a stale memory citation would actually misroute someone: the store
# itself, the always-on context, and the prose the plugin ships.
REFERENCE_SCAN_ROOTS = (
    "memory",
    "CLAUDE.md",
    ".claude/rules",
    ".claude/token-efficient.md",
    "skills",
    "agents",
    "commands",
    "scripts",
    "tools",
    "hooks",
)

# Files under memory/ that are not facts: the index, and the tier's always-on
# conventions file. Both are written in an instructional voice that the prose
# checks would fight, and neither carries frontmatter.
NON_FACT_BASENAMES = ("MEMORY.md", "shared-claude.md")

# `my own` is matched in any casing — it opens sentences as often as it sits
# mid-one. The bare pronoun stays case-sensitive: a case-folded `\bi\b` claims
# every `i.e.` in the store.
#
# `(?<![-\w])` keeps a command-line flag out, the same guard DEICTIC carries for
# compounds. `strip_code` matches an inline span within one line, so a span a
# hard-wrapping formatter broke across two leaves its tail unstripped — and a
# trailing `-I` in a `grep` invocation then reads as the pronoun.
FIRST_PERSON = re.compile(r"(?<![-\w])I(?![-\w])|\b(?i:my own)\b")

# First-person-LOOKING forms the pronoun rule misreads, removed token-level
# from each line before the prose checks match. `I/O` (as in "terminal I/O")
# loses its `I` to the bare-pronoun half; stripping the token, rather than
# carving an exception into FIRST_PERSON, keeps the rule whole — a pronoun
# beside the token still blocks. Space replacement and the boundary anchors
# keep a removal from joining its flanks into a token that matches; the form
# matches case-insensitively because the bare-`I` half only fires on a
# capital `I`, whose token spellings vary (`I/O`, `I/o`).
FIRST_PERSON_ALLOWED = (re.compile(r"(?<!\w)I/O(?!\w)", re.I),)


def strip_allowed_forms(line: str) -> str:
    for form in FIRST_PERSON_ALLOWED:
        line = form.sub(" ", line)
    return line

# `(?<![-\w])` and `(?![-\w])` keep the compounds out: `now-trivial`,
# `most-recently-modified`, `here-doc` are ordinary English, not a vantage
# anchored to the session that wrote the file.
DEICTIC = re.compile(
    r"(?<![-\w])(now|here|today|currently|recently)(?![-\w])"
    r"|this session|needs a fresh session"
)

DIRECT_NAMING = re.compile(rf"\b{GIVEN_NAME}\b")

# The pre-rename scheme was `<type>_<slug>`, the four types being the
# frontmatter `metadata.type` values. Anchoring on those prefixes is what
# separates a stale memory name from every other snake_case identifier in a
# repo full of shell.
PRE_RENAME = re.compile(r"\b(?:feedback|reference|project|user)_[a-z0-9]+(?:_[a-z0-9]+)+\b")

MEMORY_REF = re.compile(r"\bmemory/[A-Za-z0-9_./-]+\.md\b")

WIKILINK = re.compile(r"\[\[([^\[\]]+)\]\]")

# Lowercase only: git never emits an uppercase sha, while `FDA`, `CDC` and
# `EBCD` are ordinary acronyms. Five is git's floor for a usable abbreviation;
# measured over this store, `{5,40}` on bodies finds every planted commit id
# and nothing else once the two exclusions below apply.
VOLATILE_STATE = re.compile(r"\b[0-9a-f]{5,40}\b")

# An all-digit run is a number — file modes (100644, 160000), byte budgets,
# token counts. Skipping them costs the shas that happen to be all-digit,
# which is (10/16)**7 of seven-character ones, about 4%; keeping them would
# admit every five-digit figure in the store.
#
# The words are the complete a-f-only set of length >= 5, generated by regex
# over an English word list (alecjacobson.com/weblog/475.html). Of these only
# `added` occurs in the store, eight times — but the rest cost nothing and the
# list is closed, so no later word can surprise it.
HEX_WORDS = frozenset(
    """
    ababa abaca abaff accede acceded added adead aface afaced baaed bacaba
    bacca baccae baffed beaded bebed bedad bedded bedead bedeaf beebe beebee
    beefed cabda caeca caffa ceded dabba dabbed dacca daffed decad decade
    decca deeded deedeed deface defaced ebbed efface effaced fabaceae facade
    facaded faced faded feeded
    """.split()
)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", help="repository root (default: the git toplevel)")
    ap.add_argument(
        "--warnings", action="store_true",
        help="print a line per warning-level finding, not just its count",
    )
    args = ap.parse_args()

    root = args.root or git_toplevel()
    if root is None:
        print("check-memory-hygiene: not a git repository and no --root", file=sys.stderr)
        return 2

    memory_dir = os.path.join(root, "memory")
    if not os.path.isdir(memory_dir):
        print(f"check-memory-hygiene: no memory store at {memory_dir}", file=sys.stderr)
        return 2

    facts = discover_facts(memory_dir)
    names, findings = parse_frontmatter(facts, root)

    for path in facts:
        findings += check_prose(path, root)
    for path in facts:
        findings += check_wikilinks(path, root, names)
    for path in facts:
        findings += check_volatile_state(path, root)

    ref_files = discover_reference_files(root)
    for path in ref_files:
        findings += check_references(path, root, memory_scope=under(path, memory_dir))

    return report(findings, len(facts), len(ref_files), warnings=args.warnings)


def under(path: str, directory: str) -> bool:
    return os.path.commonpath([os.path.abspath(path), os.path.abspath(directory)]) == \
        os.path.abspath(directory)


def discover_facts(memory_dir: str) -> list[str]:
    facts = []
    for dirpath, dirnames, filenames in os.walk(memory_dir):
        dirnames[:] = [d for d in dirnames if d != ".git"]
        for name in filenames:
            if name.endswith(".md") and name not in NON_FACT_BASENAMES:
                facts.append(os.path.join(dirpath, name))
    return sorted(facts)


def discover_reference_files(root: str) -> list[str]:
    found = []
    for entry in REFERENCE_SCAN_ROOTS:
        target = os.path.join(root, entry)
        if os.path.isfile(target):
            found.append(target)
            continue
        if not os.path.isdir(target):
            continue
        for dirpath, dirnames, filenames in os.walk(target):
            dirnames[:] = [d for d in dirnames if d not in REFERENCE_SCAN_EXCLUDES]
            for name in filenames:
                path = os.path.join(dirpath, name)
                # `-type f` equivalent: .claude/ carries character devices
                # under a live agent sandbox, and reading one blocks forever.
                if os.path.isfile(path) and not os.path.islink(path):
                    found.append(path)
    return sorted(set(found))


def strip_code(text: str) -> list[str]:
    """Blank fenced blocks and inline spans, preserving line numbering."""
    out = []
    in_fence = False
    for line in text.splitlines():
        if FENCE.match(line):
            in_fence = not in_fence
            out.append("")
            continue
        out.append("" if in_fence else CODE_SPAN.sub(lambda m: " " * len(m.group(0)), line))
    return out


def parse_frontmatter(facts: list[str], root: str) -> tuple[set[str], list[tuple]]:
    """Map every fact's frontmatter `name:` and flag drift against the basename."""
    names: set[str] = set()
    findings: list[tuple] = []
    for path in facts:
        rel = os.path.relpath(path, root)
        text = read_text(path)
        if text is None:
            findings.append(("BLOCK", "frontmatter", rel, 1, "unreadable or not UTF-8"))
            continue
        match = re.match(r"^---\n(.*?)\n---\n", text, re.S)
        if not match:
            findings.append(("BLOCK", "frontmatter", rel, 1, "no YAML frontmatter block"))
            continue
        try:
            data = yaml.safe_load(match.group(1)) or {}
        except yaml.YAMLError as exc:
            first = str(exc).splitlines()[0]
            findings.append(("BLOCK", "frontmatter", rel, 1, f"unparseable: {first}"))
            continue
        if not isinstance(data, dict):
            findings.append(("BLOCK", "frontmatter", rel, 1, "frontmatter is not a mapping"))
            continue
        name = data.get("name")
        base = os.path.basename(path)[: -len(".md")]
        if not isinstance(name, str) or not name:
            findings.append(("BLOCK", "frontmatter", rel, 1, "missing `name:`"))
            continue
        names.add(name)
        if name != base:
            findings.append(
                ("BLOCK", "name-drift", rel, 1, f"name: {name!r} != basename {base!r}")
            )
    return names, findings


def check_prose(path: str, root: str) -> list[tuple]:
    rel = os.path.relpath(path, root)
    text = read_text(path)
    if text is None:
        return []
    findings = []
    for lineno, raw in enumerate(strip_code(text), 1):
        if SUPPRESS in raw:
            continue
        line = strip_allowed_forms(raw)
        for level, check, pattern in (
            ("BLOCK", "first-person", FIRST_PERSON),
            ("BLOCK", "direct-naming", DIRECT_NAMING),
            ("WARN", "deictic", DEICTIC),
        ):
            hit = pattern.search(line)
            if hit:
                findings.append((level, check, rel, lineno, hit.group(0)))
    return findings


def check_wikilinks(path: str, root: str, names: set[str]) -> list[tuple]:
    rel = os.path.relpath(path, root)
    text = read_text(path)
    if text is None:
        return []
    findings = []
    for lineno, line in enumerate(strip_code(text), 1):
        if SUPPRESS in line:
            continue
        for slug in WIKILINK.findall(line):
            if slug not in names:
                findings.append(("WARN", "dangling-wikilink", rel, lineno, f"[[{slug}]]"))
    return findings


def check_references(path: str, root: str, memory_scope: bool) -> list[tuple]:
    """Stale memory citations. Read raw — a dead path lives inside backticks."""
    rel = os.path.relpath(path, root)
    text = read_text(path)
    if text is None:
        return []
    findings = []
    for lineno, line in enumerate(text.splitlines(), 1):
        if SUPPRESS in line:
            continue
        hit = PRE_RENAME.search(line)
        if hit:
            findings.append(("BLOCK", "pre-rename", rel, lineno, hit.group(0)))
        # Only inside the store, where every cited path must resolve. Shipped
        # prose uses `memory/ddaanet/foo.md` as a placeholder and is right to.
        if memory_scope:
            for ref in MEMORY_REF.findall(line):
                if not os.path.exists(os.path.join(root, ref)):
                    findings.append(("BLOCK", "broken-reference", rel, lineno, ref))
    return findings


def check_volatile_state(path: str, root: str) -> list[tuple]:
    """Commit ids in a fact body. Read raw — every one in this store sat
    inside backticks, so a code-stripped scan finds nothing. Frontmatter is
    skipped whole: `originSessionId` is a UUID the harness writes into every
    file, and its dash-separated groups are 8 and 12 hex characters."""
    rel = os.path.relpath(path, root)
    text = read_text(path)
    if text is None:
        return []
    findings = []
    for lineno, line in enumerate(body_lines(text), 1):
        if SUPPRESS in line:
            continue
        for hit in VOLATILE_STATE.findall(line):
            if hit.isdigit() or hit in HEX_WORDS:
                continue
            findings.append(("BLOCK", "volatile-state", rel, lineno, hit))
    return findings


def body_lines(text: str) -> list[str]:
    """The file's lines with the frontmatter block blanked, numbering kept."""
    out = []
    in_frontmatter = False
    for lineno, line in enumerate(text.splitlines(), 1):
        if lineno == 1 and line.strip() == "---":
            in_frontmatter = True
            out.append("")
            continue
        if in_frontmatter:
            if line.strip() == "---":
                in_frontmatter = False
            out.append("")
            continue
        out.append(line)
    return out


BLOCKING_CHECKS = (
    "frontmatter",
    "name-drift",
    "first-person",
    "direct-naming",
    "pre-rename",
    "broken-reference",
    "volatile-state",
)
WARNING_CHECKS = ("deictic", "dangling-wikilink")


def report(findings: list[tuple], n_facts: int, n_files: int, warnings: bool = False) -> int:
    # Warning-level findings never block, so their detail reprints unchanged on
    # every run — dozens of lines that bury the blocking ones and the sign-off.
    # By default only the count in the summary survives; `--warnings` prints
    # them, which is what someone curating the store wants.
    shown = [f for f in findings if warnings or f[0] != "WARN"]
    for level, check, rel, lineno, detail in sorted(shown, key=lambda f: (f[0], f[2], f[3])):
        print(f"{level:<5} {check:<18} {rel}:{lineno}: {detail}")

    counts = {c: 0 for c in BLOCKING_CHECKS + WARNING_CHECKS}
    for _, check, _, _, _ in findings:
        counts[check] += 1
    blocking = sum(counts[c] for c in BLOCKING_CHECKS)

    if shown:
        print()
    print(
        f"check-memory-hygiene: {n_facts} fact{'' if n_facts == 1 else 's'}, "
        f"{n_files} file{'' if n_files == 1 else 's'} scanned"
    )
    # Every blocking check is named whether or not it fired: a check that
    # printed nothing must not look like a check that never ran.
    for check in BLOCKING_CHECKS:
        print(f"  {check:<18} {counts[check]}")
    for check in WARNING_CHECKS:
        if counts[check]:
            print(f"  {check:<18} {counts[check]} (warn)")

    return 1 if blocking else 0


if __name__ == "__main__":
    sys.exit(main())
