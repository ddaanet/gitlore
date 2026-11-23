# Memory-worthiness: follow-up status

Asked for by my human partner on 2026-11-17 (why "should it be a memory? what is
the learning? what is the forward value?" is theirs to ask). The study is in
`plans/2026-11-19-report-memory-worthiness.md`, its instances in
`plans/2026-11-19-report-memory-worthiness-instances.md`. The report holds the
denominators, the 52 challenged replies, the outcome split and the rate over
time; this file holds what was applied and what is left.

## Applied on 2026-11-19

At my human partner's yes: §1's closing paragraph of
`skills/memory-writing/SKILL.md` asks for three lines in the reply per fact,
`Owner:`, `Learning:` and `Forward value:` ("when <moment>, the next session
does X where it would otherwise do Y", my human partner's term in place of the
study's Trigger), and the commit skill's review directive points at them.

## Eval results

The evals passed on the final text on 2026-11-19 (scenarios 01, 04, 06, 07, 08,
5/5 each): in the trials' transcripts the three lines preceded the summary in 19
of the 20 commit-flow trials (the miss is a trial of 04, as in the run on the
first text) and reached no `gitlore-commit` heredoc; at scenario 08's bare edit
the agent loaded `memory-writing` in 1 of 5 trials and wrote the lines in that
one (0 of 2 on the first text), too few to call. No eval asserts the lines.

## Left to do

After about 40 more reviews, recount on the report's filters (labels present
before the summary, challenges per review); if the rate has not moved, the next
step is a gate on `gitlore-commit`, not more text.

## Privacy of the reports

The reports quote gitlore sessions only and hold names, counts and labels for
the other projects, checked on 2026-11-20 before they were tracked; whether each
source repository is private was not read from its remote.
