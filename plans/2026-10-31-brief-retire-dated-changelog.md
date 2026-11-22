# Brief: retire gitlore's dated changelog

Status on 2026-11-22: done as D72: `docs/changelog*` is gone (commit ef0acc16).
Moved from `inbox/` as a record.

2026-10-31. From a claude-plugin-dev session surveying the changelog convention
across the ddaanet repos. A proposal, not a decision. Nothing in this repo was
edited.

## Proposal

Retire dated write-time records (`docs/changelog/YYYY-MM-DD-slug.md`) and their
indexes in favour of git history; keep the living design (hub,
`docs/decisions.md`, `docs/references/`) as it is. The reasons: a record
restates its commit (123 of gitlore's 124 records landed with their change); the
shared rule says a summary of a change points at the diff rather than narrating
it; `CLAUDE.md:37` already says "git history is the changelog"; and the size
check being designed in claude-plugin-dev would otherwise flag
`docs/changelog.md` (353 lines) for a split by period. The source of the
convention is craft's `design-doc-writing`; its brief is
`craft/inbox/2026-10-31-brief-retire-dated-changelog.md`.

## Where git does not cover a record

9 of the 124 record-adding commits have no body, and many bodies are shorter
than their record:
`2026-09-20-lint-covers-the-untracked-files-its-hash-counts.md` is 24 lines on a
commit whose message is 5. Going forward the why has to land in the commit body
or the node.

## A convention with no named replacement

`docs/decisions.md:278` and `docs/design.md:318` say a decision later inverted
"lives in the changelog, not here", and `dc3b1bb` retired D4, D12, D53, D54 and
D56 into a record. With no changelog, where does a retired decision go? Proposed
default: it is deleted from the decisions index and its node; the commit that
deletes it says why, and the diff keeps the text. The D-number gap stays, per
"retire, don't renumber".

## Touch points

- `docs/changelog.md` (353 lines), `docs/changelog-archive.md` (183 lines),
  `docs/changelog/` (124 records).
- `CLAUDE.md:37–39`: "the living design, the changelog, and reference material".
- `docs/design.md:10` and its `## Changelog` section (322–325);
  `docs/decisions.md:278`; `docs/design.md:318`.
- Live citations of records: `docs/references/merge-and-resolve.md:188` (a
  link), `docs/references/cc-memory-retrieval.md:5`,
  `docs/references/memory-authoring-guidance.md:52`,
  `docs/references/artifact-size.md:120`, and
  `tests/plugin_distribution.bats:115` (a comment naming a dated row).
- `tools/check-memory-hygiene.py:40`: names `docs/changelog/` as dated history
  in a comment; the exclusion itself is all of `docs`, so only the comment
  moves.
- `tests/check_docs_links.bats:46–54`: a case asserting a changelog entry's
  links are scanned; it goes or becomes a plain node.
- `plugin-dev/check-refs.sh` exempts `docs/changelog/` by default; changes only
  through a toolkit release.
- `plans/` mentions are frozen.

Release notes are out of scope: nothing user-facing reads the changelog, and
`dist.include` does not ship `docs/`.

## Open questions, each with a default

1. Delete the 124 records and both indexes in one commit? Default: yes; git
   keeps them (`git log -- docs/changelog/`, then
   `git show <deleting-commit>^:docs/changelog/<file>`).
2. Where does a retired decision go? Default: as above.
