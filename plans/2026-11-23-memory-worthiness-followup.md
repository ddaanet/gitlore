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

## Recount of 2026-12-02

Main sessions under `/Users/david/code/` from 2026-11-19 23:06 to 2026-12-02,
each counted once. A review is a shown summary with `== <store> ==` headers plus
the human reply. Single-fact proposals in prose were only skimmed, so the
challenge counts are a floor. A review is exposed when the skill body loaded in
its session carries `Forward value`; the text first shipped in 0.15.0
(2026-11-28), and sessions on 0.14.0 or a stale `dist/plugin` ran without it.

| | Reviews | Three labels before the summary | Challenged on worth or owner |
|---|---|---|---|
| Exposed | 10, in 9 sessions | 10 | 1 |
| Not exposed | 22 | 0 | 2 |

How the 32 reviews were found, to repeat it: in each main transcript, join the
assistant text between two human messages, the human ones being `type:"user"`
entries with text and none of `isMeta`, `isCompactSummary` or a tool result. The
next count also leaves out `isSidechain` entries, task notifications, command
wrappers, side-agent relays and interrupts, as the report did. Keep the turns
with a line that is only a `== <store> ==` header, and look for the labels
before the first header. A turn that only refers back to a summary shown earlier
counts once, with the labels of the turn that showed it (4ef55e2f). The skill
body a session loaded is the `isMeta` entry opening with
`Base directory for this skill:` and a path in gitlore's `skills/memory-writing`
or `skills/commit`; its text, not the version in the path, says whether it
carries `Forward value`. The `edify` and `claudeutils` directories hold the same
sessions. The exposed sessions are 979879f0 (two reviews), 4ef55e2f, 7f02d4b7,
efad0bef, 19950cdb, 2e53053f, 5df31c74, 0aefe802 and 85a67553.

- The exposed challenge (cc-statusline 979879f0) is my human partner picking the
  owner's inbox after the `Owner:` line had named that owner and asked. No
  exposed reply raised a worth or owner question the lines had not.
- The two unexposed ones are cc-statusline a632831f (owner) and dvf-map a653c419
  (worth, dropped).
- The baseline for this count is 17% to 20%. The report's 22.5% is 52 of 231 and
  also counts 7 replies on placement or clarity alone; challenges on worth or
  owner are 45 of 231. Those 231 include 7 prose proposals, all challenged,
  which this count leaves out, and the report does not say which class each was
  in: without them the old rate is between 38 and 45 of 224.
- The labels meet the report's 90% target. The challenge rate is undecided: at
  17% to 20%, 10 reviews give at most 1 challenge 37% to 47% of the time, and
  the unexposed reviews of the same weeks are also below it (2 of 22).

## Left to do

- [x] Recount challenges per review once the exposed reviews accumulate. Done
      2026-12-15 over 29 reviews (22 exposed): 2 challenges, 9% exposed, below
      the 17% to 20% baseline. See
      `plans/2026-12-15-memory-worthiness-recount.md`.
- [x] Gate on `gitlore-commit` if the rate is not below the baseline. Not
  needed; a recorded case above the baseline reopens it.

## Privacy of the reports

The reports quote gitlore sessions only and hold names, counts and labels for
the other projects, checked on 2026-11-20 before they were tracked; whether each
source repository is private was not read from its remote.
