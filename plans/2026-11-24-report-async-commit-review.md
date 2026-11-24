# Report: should the per-commit medium review run asynchronously?

Date: 2026-11-24. Answers the evidence request in
`plans/2026-11-23-async-commit-review.md`. Read-only research over session logs
and git history; nothing was run from the repo's entry points.

## Conclusion first

- Per-commit medium review is not mostly noise: about two reviews in three (108
  of 159, gitlore 2026-10-26 to 2026-11-24) led to at least one fixed high or
  medium finding, 262 findings in all.
- A late fix would have collided with the next work often, not rarely. Of 159
  review-to-fix units judged in gitlore (unlike units, see Method), 67 (42%)
  would have been independent of the next slice, 24 (15%) touch the same file,
  40 (25%) the same lines, and 28 (18%) change a contract or decision the next
  slice builds on. The design-change share is the one that costs rework, and it
  clusters in the work that matters (contracts, skill routing, test premises).
- About 47% of reviews are reviews of a fix commit. Those chains are sequential
  by construction: the next round reviews the previous round's fix.
- Recommendation: do not make the review asynchronous as a blanket rule. Allow a
  background review only when the next slice is file-disjoint from the reviewed
  commit and from what a fix would touch, and keep red-test reviews and
  fix-commit reviews blocking. The evidence for the narrow form is in the
  section on observed late reviews.

## Method and coverage

Sources:

1. gitlore main sessions, `~/.claude/projects/-Users-david-code-gitlore/*.jsonl`
   (240 transcripts, 101 session directories with sub-agents), 2026-09-22 to
   2026-11-24.
2. Sub-agent transcripts under each session's `subagents/` directory. 392
   gitlore sub-agents have a review-like description. Reading their final
   messages showed the reviewer's raw report is a JSON list of findings (file,
   line, summary, failure scenario) with no severity: of 96 parseable reports
   the count per report was 3 to 10 (mean about 7.7, 20 at the cap of 10).
   Severity and the fix or decline verdict are assigned by the main thread in
   its triage message, so the main-thread messages are the source for the
   counts. About 300 of the 392 sub-agent finals are not a report at all (a
   wrapper that delegated to a nested forked agent, an acknowledgement, or an
   empty message), which is why the sub-agent count is not the review count.
3. Git history of gitlore (999 non-merge commits) and, for the conflict
   judgement, `git show --stat` and hunk comparison of each fix commit against
   the commits that followed the reviewed commit.
4. Sibling repositories' project directories, same method, counts only (see
   Privacy).

Procedure: a script extracted every non-sidechain assistant message that
mentions a review and a verdict word (finding, high, medium, low, blocker,
clean, converged, declined), per project, truncated to 1800 characters, ordered
by time. gitlore gave 756 messages (733 KB), split by time into six chunks. Six
sub-agents (Sonnet) each read one chunk whole and, for the conflict judgement,
checked the fix commits against git; two more covered the siblings. One review =
one reviewed commit or range plus one verdict; the same verdict repeated in a
progress, verdict and recap message was counted once. Conflict verdicts per
fixed finding (or per fix commit or cluster where findings were grouped):

- none: the fix touches areas the next slice did not touch;
- file_overlap: same file, different region (a late fix merges trivially);
- line_overlap: same lines or paragraphs (a late fix has to be re-derived or
  redone);
- design_change: the fix changes an interface, contract or decision the next
  slice built on or tested.

Limits, all of which bias the numbers one way or the other:

- Verdicts are counterfactual. The next slice did not run in parallel in most
  cases, and in some chunks 15 of 34 review-to-fix pairs had no commit at all
  between the reviewed commit and the fix.
- The unit of a verdict varies by chunk (per finding, per fix commit, per
  cluster of fix commits), so the totals below add unlike units. The shares are
  indicative.
- Hash comparison does not see semantic coupling, so design_change is probably
  undercounted.
- The digest truncates long messages: low counts are lower bounds, and some
  clean reviews are missing.
- Severities: the digest rarely rates findings individually. Where it states "N
  issues, all fixed" they are counted as medium. The two highs per chunk are the
  ones the main thread named as high.
- Sessions under the `*--claude-worktrees-*` and tmp project directories were
  not read.
- The 2026-11-17 release runs are release-wide reviews (cascade, high effort
  across main...dev) and are excluded from the per-commit counts, as are
  simplify passes.
- Reviews before 2026-10-26 in gitlore were slice, commit or branch reviews by
  reviewer agents, before the per-commit medium convention; they are reported
  separately.

## 1. What the per-commit reviews found (gitlore)

Per-commit medium reviews, 2026-10-26 to 2026-11-24, by chunk of the digest:

| Period | Reviews | Of a fix commit | With fixed high or medium | Clean or lows only | Fixed high / medium | Lows declined |
|---|---|---|---|---|---|---|
| 10-26 to 11-01 | 29 | 7 | 19 | 10 | 1 / 57 | 92 |
| 11-01 to 11-10 | 40 | 25 | 33 | 7 | 0 / 103 | 124 |
| 11-10 to 11-13 | 18 | 9 | 13 | 5 | 0 / 21 | 75+ |
| 11-13 to 11-19 | 33 | 18 | 17 | 16 | 0 / 34 | 39 |
| 11-19 to 11-24 | 39 | 16 | 26 | 13 | 1 / 45 | 76 |
| Total | 159 | 75 (47%) | 108 (68%) | 51 | 2 / 260 | 406+ |

(The 11-19 to 11-24 chunk counts 46 fixed high or medium findings, one rated
high; the table splits it as 1 / 45. The totals row is the column sums: 262 high
or medium in all.) Twenty reviews in the 11-13 to 11-19 chunk have no stated
counts and are in the review column only. The lows are declined as the
convention says, apart from about 45 low drift items in the last chunk that the
main thread folded into a fix without a re-review (doc drift is not
re-reviewed).

Before the convention (2026-09-22 to 10-26): 16 slice, commit or branch reviews
by reviewer agents, 7 with a fixed high or medium finding (1 high, about 9
medium), 4 lows declined.

Category of the fixed findings (10-26 to 11-24; the last chunk's figure includes
the fixed low drift items, so the categories sum to 306 against 262 rated high
or medium findings):

| Category | Count | Share |
|---|---|---|
| doc_drift (doc, comment, skill text stale or contradicting the code or a decision) | 162 | 53% |
| correctness_bug (wrong behaviour in a script) | 88 (+3 unrated) | 29% |
| design_or_contract (changes an interface or decision) | 27 | 9% |
| other | 14 | 5% |
| test_gap | 13 | 4% |
| unknown | 2 | 1% |

Highs are rare: gitlore has 2 in 159 reviews (one a rejected approach, the
credential-cut commit `3a51698d`, later reverted in `8c893b80`), plus 1 in the
pre-convention set. The siblings had 5 highs in about 250 reviews. Nearly
everything is "medium", and more than half of that is documentation drift, which
is cheap to fix late and rarely changes what the next slice does.

The reviewer returns 3 to 10 findings every time; the triage keeps about 1.6 per
review (262 over 159) and declines the rest. A clean review (no high or medium)
occurs in about one review in three, and among reviews of fix commits it rises
towards one in two in the last two chunks (9 of the 16 clean reviews in the last
chunk were re-reviews of fix commits).

## 2. Would a late fix have conflicted?

Verdicts, by chunk (units as described above):

| Period | none | file_overlap | line_overlap | design_change |
|---|---|---|---|---|
| pre-convention (09-22 to 10-26, 14 cases, 3 unknown) | 5 | 0 | 9 | 3 |
| 10-26 to 11-01 (26 units) | 13 | 4 | 4 | 5 |
| 11-01 to 11-10 (20 clusters) | 6 | 8 | 3 | 4 |
| 11-10 to 11-13 (21 findings) | 13 | 0 | 6 | 2 |
| 11-13 to 11-19 (30 findings) | 11 | 4 | 10 | 5 |
| 11-19 to 11-24 (44 findings, 34 pairs) | 19 | 8 | 8 | 9 |
| gitlore total, per-commit convention (142) | 62 | 24 | 31 | 25 |
| gitlore total with pre-convention (159 known) | 67 | 24 | 40 | 28 |

Percentages quoted in the conclusion use the 159-unit total (the 142 plus the 17
pre-convention cases with a verdict): 42% none, 15% file overlap, 25% line
overlap, 18% design change.

The siblings give a similar picture with a different unit. Two repositories
(claude-plugin-dev and handoff): all 58 fix commits compared with the next two
commits outside their own review chain: 33 none, 8 file_overlap, 16
line_overlap, 1 design_change (by findings: 75, 20, 48, 1). Four repositories
(sandbox-lies, shell-gotchas, devddaanet, plugin-craft; sample of 22 fixed
findings): 10 none, 4 file_overlap, 7 line_overlap, 1 design_change; 5 of the 7
line overlaps were a changelog retired on 2026-11-01 and would have been trivial
merges.

What the line and file overlaps are, in gitlore: mostly a fix round colliding
with the next round of the same chain (not an independent slice), or two edits
to the same doc paragraph or the same `TODO.md`. A late fix there would be
re-derived by the fixer against the current text; that is a cost, not a break.
The design_change cases are the ones that argue for blocking, so they are
listed.

### Cases where a late fix would have conflicted (gitlore)

- `b992a505` (fix of the `9d3976f` review) and the husky slice `0326c544`: same
  lines in `installation.md` and `session-start.sh`.
- `9830589a` (fix of the `df0ab91` review) and the locale slices `2356910f`,
  `c6b28dc5`: same lines of `rewrite-guard.sh` and `gitlore_fetch_bounded`.
- `4a7dc0be` (slice 2 fix, rewrite-scripts branch) and `e468b8ae`: the next
  slice rewrote the same arms of `memory-commit-batch.sh`.
- Round-2 finding R2 became `record-rewrite.sh --rebuild` and decision D63 in
  `ccd9d739`; `084d35f1` built on it and `ffece527` later removed it. A late fix
  would have built the next slice on code that the fix then rewrote
  (design_change).
- `984122a4` moved the dirty-forked-root refusal to the tier take, and
  `e6342d32` was built on that placement (design_change); its predicate was
  extended again by `f335b1d9` and `69568a9a`.
- `7d95fbf` then `069c730` changed the abort-merge contract twice, and the docs
  slice `58b3e13` had to follow the code instead of its plan text; `79829fa`
  (revert-pin path list) and `ab28734` (what the take records, with `e46a809`
  flipping tests that build on it) are the same kind.
- The review chain of `4726e3d` (fixes `0e06e32` to `7bdb81d`) was followed by
  `920a377`, which removes the staged-gitlink reset from the same functions; the
  plan `plans/2026-11-09-reverse-d78-premise.md` calls it a human call
  (design_change).
- `9c5f4da7` (Loop-route fix) set the contract that `3be4452d` and its tests
  build on; `670779fd` rewrote the lines `658b83d5` had just written
  (turn-2-routes.md took five rounds). `be68d8b6` made a refused-push install
  exit 0, which slice 4's skill text depends on.
- `8a44d47b` rewrote the D85 claim of one binding per file after the review
  round that preceded it.
- `b8e7ac48` edited the session.md passage that `82703275` (the session-node
  split, 213 lines changed) then rewrote.
- D71 `f45cef5` / `1c93b2f` / `c3eb91e` and the D72 plan review: the fix rewrote
  plan text and red-test requirements that the next step's agent executed; D70
  commit 2 had a removal moved into it.
- `dc0a9b2f` fix pushed `scripts/lib/resolve-sync-memory.sh` over the 20000-byte
  cap, so a move-only split (`1f83e2bb`) had to land first and the fix patch was
  re-applied. Size caps turn a late fix into a forced reorder.
- `d9086a5f` skill text was fixed twice and an eval rerun was stopped because it
  was grading replaced text; `34bd8470`'s recall fallback finding was copied
  into the commit skill by `8c8663df` (the late fix would have fixed one copy).
- `9dbb31f7` then `5b7b3585`: the D88 parent-pointer rule was replaced twice by
  review findings.

Two practical couplings that are not file conflicts: some fixes were held so two
`just precommit` runs did not overlap in one tree (the gate takes about 9
minutes and is per tree), and red tests left in the tree would have failed a fix
commit's gate (2026-11-01, commit 2 red tests waited).

## 3. Did a review find a blocker that changed the next stage?

Medium reviews (gitlore), the events where the verdict stopped the next stage,
reordered it, added a slice or put a question to my human partner:

| Period | Events |
|---|---|
| 09-22 to 10-26 (pre-convention) | 6 |
| 10-26 to 11-01 | 4 |
| 11-01 to 11-10 | 2 to 3 (one inferred from plan text) |
| 11-10 to 11-13 | 7 |
| 11-13 to 11-19 | 7 |
| 11-19 to 11-24 | 8 |
| Total | about 34 over about 175 reviews |

Examples: the 11-10 round-3 review showed the fork-1 option could not be
completed entry by entry, so the slice stopped for a decision; reviews of
`0f4b546`, `21db5c5` and `f2ad6b4` each inserted a slice or a question; the
revert-pin red review found its planned remedy loops, so green was held; the
Loop-route finding produced a new slice; `c199a2f` and `29da012` forced a
reorder and widened slice B; the review of `3a51698d` found the credential-cut
approach could not be completed and it was reverted; `dc0a9b2f` and `9dbb31f7`
reopened the design.

Red (test) reviews, gitlore: 36 identified (12, 5, 6, 6, 4, 3 by period). At
least 11 found a blocker of some kind and 6 changed the next stage (2 before the
convention: the T4 red review found the plan's add-tier fix unworkable and
stopped for a decision; 3 in 11-01 to 11-10: the commit 3 red tests, the slice
(a) plan (a tiers-first bullet plus a question) and the slice (d) plan, a hint
that fails when followed; 1 in 11-10 to 11-13: revert-pin). The later chunks
report none. Siblings: 12 red reviews, none changed the next stage. The red
verdicts are lower bounds (verdict messages not in the digest were not chased,
apart from the last chunk's three).

Siblings, blockers that changed the next stage: 4 in claude-plugin-dev and
handoff, 8 in the other four repositories (4 asked my human partner, 2 held a
merge, 1 redesigned a fix and added a slice, 1 changed a recommendation). The
report from the second group notes several were loops of review rounds on one
prose section, not defects that forced a redesign.

## Observed late reviews (the closest thing to an async trial)

The logs contain reviews that did run late, and the evidence is mixed but
favourable to the narrow form:

- gitlore 11-10: the sentinel and husky slices ran during the `27488cfa` review
  and its follow-up fix; the later wider-yield fix `b3bc448a` touched no file
  they changed. No conflict.
- devddaanet: a review of a rewrite was triaged five days later; an intervening
  commit had rewritten the same design doc, but none of the eight fix hunks
  overlapped, and the fix landed without conflict. Four other deferred reviews
  showed no ill effect (three returned no high or medium findings).
- shell-gotchas: a review the main thread had skipped ran later and found 3
  medium findings.
- gitlore 11-19: the `b0f008ee`/`7d0590da` plan fix waited for a task agent to
  release its plan file; the hold was on a file, not on the review.

## Recommendation

1. Keep the review blocking by default for a commit whose fix surface is a
   contract: scripts, skill routing text, a decision record, anything a
   following red test is written against. That is where the design_change cases
   and the 34 stage-changing blockers come from.
2. Allow it to run in the background, with the next slice starting, only when
   (a) the next slice names a file set disjoint from the reviewed commit's
   files, and (b) it is not a re-review of a fix commit. By the data this covers
   the none and file_overlap cases (about 55% of review-to-fix units) and the
   doc_drift half of the findings, and costs little because the late fix is
   re-derived against the current text. The gate runs about 9 minutes per tree:
   a background fix still needs its own worktree or a hold on the gate.
3. Keep red-test reviews blocking before green: a red review changes the next
   stage in about one case in six in gitlore (6 of 36, lower bound) and the plan
   it corrects is what green builds.
4. Do not run the next slice before the medium review of a fix commit settles:
   47% of reviews are of fix commits and they form chains whose rounds overlap
   by construction.
5. This is a process change, so it needs a decision entry and a pass of
   `edify:review` if adopted. Not done here.

If my human partner prefers one switch, the evidence does not support a blanket
asynchronous review: about 18% of review-to-fix units are design changes and
about 34 of about 175 reviews (19%) changed the next stage, and whether a late
fix is free is knowable beforehand only by file overlap.

## Privacy

Quotations and commit hashes come only from gitlore. Sibling repositories
(claude-plugin-dev, handoff, sandbox-lies, shell-gotchas, devddaanet,
plugin-craft, craft) contribute counts, dates and labels only; no hash, excerpt
or description of their content appears here. Edify was not covered.
