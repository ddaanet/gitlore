# Memory-worthiness: recount of 2026-12-15

The second recount of the three-line reply (`Owner:`, `Learning:`,
`Forward value:`), shipped in 0.15.0 on 2026-11-28. Method, filters and the 17%
to 20% baseline are those of `plans/2026-11-23-memory-worthiness-followup.md`;
the study is `plans/2026-11-19-report-memory-worthiness.md`.

## Result

| | Reviews | Challenged on worth or owner | Rate |
|---|---|---|---|
| Exposed (skill body carries `Forward value`) | 22 | 2 | 9% |
| Not exposed (2026-11-28, sessions on the old text) | 7 | 0 | 0% |
| All from 2026-11-28 | 29 | 2 | 7% |

Baseline 17% to 20%: the exposed rate is below it. The labels stood before the
first `== <store> ==` header in 20 of the 22 exposed reviews; in 1 more they
followed the summary block in the same message (a2fc9f37), and in 1 they were in
the turn that showed the summary, not the turn of the reply (4ef55e2f). The 7
unexposed reviews carried none.

The two challenges:

- cc-statusline 979879f0, 2026-12-01: owner. My human partner sent the note to
  the owner's inbox instead of keeping the memory fact. The `Owner:` line had
  named that owner and asked. It is the same challenge the 2026-12-02 recount
  counted.
- gitlore e5c006c7, 2026-12-07: worth. "that's not an approved workaround, that
  would be normalization of deviance": the fact recorded a workaround as
  approved that was not. The three lines preceded the summary; the `Learning:`
  line repeated the claim.

## Confidence

- 22 exposed reviews is under the 40 the plan asked for, at the 2 to 3 a day
  seen before; the rate since 0.15.0 is about 1.5 a day.
- With 2 of 22, the 95% upper bound (Clopper-Pearson) is about 29%. If the true
  rate were 17%, 2 or fewer of 22 happens 25% of the time; at 20%, 15%. Over all
  29, 11% and 5%. The point estimate is below the baseline; the data do not
  exclude it.
- The count is a floor. The detector finds reviews by the `== <store> ==`
  header, so a single fact proposed in prose with no summary is not counted; the
  2026-11-19 study found its detector at about 74% recall, with 15% of the
  challenges found only by reading. The 25 other turns that mention
  `gitlore-commit`, `Forward value` or a summary without a header were read from
  their tails: none was a memory review.
- The reply `ex` (a1595c75) is read as a mistyped approval.
- Replies carrying an extra instruction with the approval ("approved, and commit
  the agents.md wiring", "delegate commit briefs as plans in their
  implementation commit") are not challenges.

## Decision

The rate is not shown to be at or above the baseline, so the gate on
`gitlore-commit` the follow-up plan names is not added. The `TODO.md` item is
removed. It is reopened by a recorded case, not by date: a run of challenges on
worth or owner in sessions that loaded the three-line text.

## Method, to repeat it

1. Main transcripts under `~/.claude/projects/-Users-david-code-*/*.jsonl` (2087
   sessions; the `edify` and `claudeutils` directories hold the same sessions,
   each counted once by id), no `subagents/` files.
2. A human message is a `type:"user"` entry with text and none of `isMeta`,
   `isCompactSummary`, `isSidechain` or a tool result, and not a task
   notification, command wrapper, side-agent relay or interrupt. Join the
   assistant text between two human messages.
3. A review is a turn that joins to a line that is only `== <store> ==` (code
   fence, blockquote and emphasis markers allowed), replied to on or after
   2026-11-28. Task notifications do not end a turn, so a summary can be
   answered in a later turn than the one that showed it (7f02d4b7 was answered
   by an `ok` two days later). Several headers in one turn are one review
   (8c8fbd1c, 4 stores).
4. Exposed: a session whose `isMeta` entry opening
   `Base directory for this skill:` names `skills/memory-writing` or
   `skills/commit` and whose text contains `Forward value`. All 7 unexposed
   reviews are from 2026-11-28, before the release reached those sessions.
5. A challenge is a reply that questions the fact's worth, owner or tier. Every
   reply was read; the other 27 are approvals.
