# Asynchronous per-commit review: parked

Later session, raised by my human partner on 2026-11-17, not for now: consider
making the per-commit `/code-review medium` asynchronous, so it no longer blocks
the next slice.

Status: parked by my human partner on 2026-11-19; decided on 2026-11-24 after
the evidence (`2026-11-24-report-async-commit-review.md`): the narrow form is
adopted. The review runs in the background only when the next slice touches none
of the reviewed commit's files; fix-commit and red reviews stay blocking. The
change to `edify:review` went to edify as
`inbox/2026-11-24-brief-narrow-async-review.md`.

## Evidence to gather first

The evidence is in the session logs
(`~/.claude/projects/-Users-david-code-gitlore/*.jsonl` and the sibling repos'
project directories): what kind of finding the per-commit medium reviews have
found so far, and whether fixing them later would have conflicted with the work
that followed the reviewed commit. There are enough of those reviews now (the
five 2026-11-17 release runs alone had dozens) to answer it.

## Raised again on 2026-11-19

My human partner raised it again on 2026-11-19, as the evidence that would also
settle whether a slice loop may start green before the red review reports and
the next slice before the medium review does: how often a test review or a
medium review found a blocker that changed the next stage.
