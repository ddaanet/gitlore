# Report: should memory-writing carry pre-proposal questions?

Written on 2026-11-19, before its recommendation was applied: every quote, line
number and byte count it gives for `skills/memory-writing/SKILL.md` is of the
file as it stood before commit d9086a5f.

Question from my human partner: they often have to ask "should it be a memory?
what is the learning? what is the forward value?" themselves. Should
`skills/memory-writing/SKILL.md` carry those as questions the agent answers
internally before it proposes a fact or a summary?

Short answer: yes, as one small replacement of an existing paragraph, not as new
material. Across 22 projects with reviews, 52 replies of my human partner, in 13
of them, challenged a proposed memory on worth or ownership, corrected its
placement, or said it could not be followed, in about one episode in four. Every
one of them post-dates the `memory-writing` ladder that covers its group, and
the skill had been invoked in the session before the proposal in 46 of the 52.
What recurs is skipping the passage, so the verdict has to be written out where
it can be seen. The owner check carries most of the weight.

## Coverage and method

- Logs: every directory under `~/.claude/projects/` (355; 328 hold a main
  session). 51 are checkouts under `/Users/david/code/` (1881 sessions,
  2026-07-22 to 2026-11-19), 22 of them with at least one review. The other 277
  directories (461 sessions) are `/tmp` eval, probe and harness runs with
  scripted prompts; they hold one `gitlore-commit` run, in an eval, and are
  excluded. Transcripts begin 2026-07-22 (handoff), 2026-08-12 (micro) and
  2026-09-20 or 21 for the rest, so July and August are thin.
- Directories with hits, sessions in the directory, sessions with a review,
  reviews shown, commit runs, challenged: gitlore 227, 28, 41, 29, 9; handoff
  254, 28, 36, 30, 5; sandbox-lies 290, 14, 31, 16, 6; claude-plugin-dev 192,
  17, 23, 19, 6; devddaanet 92, 12, 16, 12, 5; shell-gotchas 56, 6, 15, 8, 5;
  home 38, 7, 14, 5, 5; claudeutils 82, 8, 10, 6, 5; plugin-craft 33, 6, 7, 7,
  0; micro 32, 3, 5, 6, 1; prohibitions 25, 5, 6, 4, 0; craft 19, 4, 6, 4, 1;
  onekeys 18, 1, 4, 3, 1; other 56, 3, 3, 4, 0; ghmem 62, 3, 3, 3, 2;
  candidature 25, 3, 3, 3, 0; gitmoji 28, 1, 2, 2, 0; micro-craft 25, 2, 2, 1,
  1; skills 21, 1, 1, 1, 0; cwd-safety 1, 1, 1, 1, 0; general 7, 1, 1, 1, 0;
  dvf-map 3, 1, 1, 1, 0. The `claudeutils` directory holds the sessions of the
  edify project under its old name, and the `edify` directory repeats them; each
  session is counted once.
- Scanned with no hit (29 checkouts): the 18 `.claude/worktrees/` directories of
  gitlore, handoff, plugin-craft, claude-plugin-dev, sandbox-lies and
  devddaanet, plus cc-statusline, claude-plugins, edify (the duplicate), one
  other, enter, learnrust, micro-contrib, prompt-fzf and the three
  claude-plugin-dev scratch directories.
- Sub-agent transcripts: 3257 of them sit beside the real sessions. My human
  partner answers only the main thread, and a sub-agent runs `gitlore-commit`
  only after a main-thread approval (2 runs in all, both in gitlore, 2026-10-27
  and 2026-10-29, during the commit-command build). I excluded them, as the
  session-transcripts skill's layout implies.
- Reading: the human messages are `type:"user"` entries with string or text-only
  content, `isMeta`, `isCompactSummary` and `isSidechain` excluded, then task
  notifications, command wrappers, side-agent relays and interrupts removed. I
  keyed on structural flags, not content.
- Visibility: I could not confirm that any repository is public, because GitHub
  is unreachable from this sandbox, and I did not work around that. Quotes in
  this report and in the instances file therefore come only from gitlore
  sessions, the repository this report lives in; every other project appears as
  identifiers, dates, counts and labels.

## The denominator, built from the mechanism

A review is a shown summary or proposal plus the human reply to it. Three forms
of commit and two forms of summary appear in the logs; dates are first and last
appearance.

| Form | What the log shows | Appears |
|---|---|---|
| Commit F0 | The agent writes `.claude/gitlore-memory-message` (Write or `cat >`), often with `.claude/gitlore-commit-memory`; a hook commits | 2026-07-22 to 2026-10-30, 76 runs |
| Commit F2 | `bash "$(git config gitlore.commitCommand)" -F - <<'EOF'` | 2026-10-11 to 2026-10-31, 30 runs |
| Commit F3 | `gitlore-commit <<'EOF'` with `== <store> ==` sections | 2026-10-29 to 2026-11-19, 60 runs |
| Summary S1 | A blockquote or fenced message ("Memory summary for approval", "Proposed commit message"), no section headers | 2026-07-22 to 2026-10-28, 144 reviews; 22 further straggle through later sessions |
| Summary S2 | A fenced block with `== ddaanet ==` or `== memory ==` headers | first drafted 2026-10-27, shown from 2026-10-29 to 2026-11-19, 79 reviews |
| Single-fact proposal | The agent proposes a fact or its placement in prose, no summary yet | 7 found, all challenged |

Counts per month (reviews shown including 8 found only by reading; commit runs
after removing copied sessions):

| Month | Reviews shown | Commit runs |
|---|---|---|
| 2026-07 | 3 | 3 |
| 2026-08 | 2 | 2 |
| 2026-09 | 48 | 22 |
| 2026-10 | 108 | 94 |
| 2026-11 (to 19th) | 70 | 45 |
| Total | 231 | 166 |

Redrafts: 20 replies forced a rewrite before approval (11 asked for wording
changes, 9 challenged and left the fact reworded), and 7 more were approved with
a change the agent applied. The 166 commit runs fall in 130 session-days and the
reviews in 166 session-days; 183 session-days hold a review or a run or both.

Cross-checks, and the gap:

- The two counts against each other: 231 reviews against 166 runs. 65 reviews
  have no run: challenged threads that ended in a drop or a move (20
  session-days) and the redraft rounds that preceded the approved one. 17 runs
  sit in session-days with no detected review: 11 in October, 4 in September and
  2 in November; their summaries match the miss classes in the sample below.
- Against git, in the window where the logs and the headers both exist
  (2026-10-29 to 2026-11-19): 40 F3 runs carry a `== ddaanet ==` section,
  against 48 non-merge commits in `memory/ddaanet`; the 8 extra are 2026-10-29
  to 10-31 commits made through F0 and F2 runs, whose store the log does not
  name. In November alone it is 29 against 30. Root memory: gitlore's own
  `memory/` log has 3 non-merge commits in November and the gitlore sessions
  carry 2 root sections. The tier log has 444 commits, 119 of them merges and
  about 320 authored; `memory/` has 248, most of them before the transcripts
  begin.
- The large gap is July to September: 231 tier commits against 27 runs, because
  transcripts exist only from 2026-07-22 for one project and 2026-09-20 or later
  for the rest, and the tier log includes mount and merge housekeeping.
- A run commits one or two stores, so runs and commits match only per store.

## Classification of the 231 replies

| Reply | Count |
|---|---|
| Approved as shown ("ok", "approved", "y", "commit") | 149 |
| Approved after a wording change (7 approved with an applied change, 11 asked for a rewrite first) | 18 |
| Challenged on worth or ownership | 45 (worth 21, owner 26, 2 carry both) |
| Corrected on placement only (tier or owner) | 3 |
| "Cannot follow this" only | 4 |
| Other (a question, a design aside, a pointer) | 12 |

Challenged on worth or ownership includes 1 reply that also said it could not be
followed and 1 that also corrected the tier, so the replies that challenged or
corrected anything total 52, in 47 sessions. The per-instance table is in
`2026-11-19-report-memory-worthiness-instances.md` (class, outcome, whether the
skills were invoked; description and quote for gitlore rows only). Verbatim
wording is rarer than the paraphrase: "learning" asked as a question in 6
replies, "should it be a memory" in 2, "forward value" or "forward relevance" in
2, "non-obvious part" in 1; the common wording is the ownership one ("belong
in", "should that be in `<owner>`", "that should be a brief"), 26 replies.

## Conclusions on the full data

Challenge rate. 52 of 231 replies (22.5%); 47 of 183 session-days (25.7%);
correcting for the measured miss rate of the detector, 23 to 26% of episodes. On
the narrow definition the first pass used (worth or ownership) it is 45 of 231
(19.5%) against its 6 of 37 (16%), and its broader table of 10 instances was 27%
of 37. The rate is the same; the count rose from 6 to 45 because the denominator
rose from 37 to about 183. The pattern is not specific to gitlore: 9 of 41
reviews there (22%), 43 of 190 elsewhere (23%).

Outcome split of the 52: moved to the owning artifact 28 (54%), dropped 13
(25%), reworded and kept 9 (17%, two of them also moved or dropped in part),
kept as proposed 2 (4%). The proposal changed in 50 of 52 (96%); the first pass
saw 6 of 6.

Groups, and the passage that covers each (all dates from `git log` of the
skill):

| Group | Replies | Covering passage | Existed before the first instance (2026-09-17)? |
|---|---|---|---|
| A. Worth: no learning beyond the instance, a one-off, forward value | 21 | Q1, Q3 and the closing "new learning" paragraph of §1 | Yes, from 2026-08-28; the benefit test that opens §1 from 2026-09-02 |
| B. Another artifact owns it | 26 | Q2 and its owners list; the `owned-projects.md` inventory read since 2026-10-26 | Q2 yes (08-28); inventory later |
| C. A rule that must act unprompted, filed as a symptom fact (a sub-case of B; about 5 went to a CLAUDE.md or a prohibition hook) | in B | Q5 and §7 | Yes |
| D. Right to exist, wrong tier or owner | 4 | Q6, §5, `references/tier-routing.md` (split out 2026-11-01) | Q6 yes; reference later |
| E. Cannot follow | 5 | §2; the summary's format is in `skills/commit/SKILL.md` since 2026-10-27 | §2 yes |

Of the 26 owner challenges, 17 came before the inventory (39 days) and 9 after
(25 days): about 0.44 and 0.36 per day, so the inventory did not lower the rate.
A challenge after 2026-10-26 drew 25 of the 52 replies, after the 2026-11-01 hub
restructuring 21 (30% of the 70 reviews in 2026-11-01 to 11-19).

Skill invoked before the proposal. In 46 of the 52 challenged cases, and in 176
of all 231 reviews: invoking it does not prevent the challenge. Since
2026-10-27, when `gitlore:commit` tells the agent to invoke `memory-writing`
before drafting: 20 of 85 reviews with it invoked were challenged (24%), 5 of 25
without (20%). Before then the 30 reviews without it had 1 challenge, but those
are mostly handoff checkpoints committing a fact already written, so I do not
read that as an effect. `gitlore:commit` was itself invoked before the proposal
in 19 of the 52.

Over time. Reviews 2026-09-17 to 10-25: 27 of 110 challenged (25%). 2026-10-26
to 10-31: 4 of 46 (9%), a run of one-word approvals on 10-31. 2026-11-01 to
11-19: 21 of 70 (30%), of which 10 on worth. By month 31% (Sep), 15% (Oct), 30%
(Nov). The rate is not falling with the later skill edits.

Agent-initiated drops before any approval were not recounted on the full data;
the first pass saw at least 6 in gitlore.

## Does the first-pass recommendation still follow?

It follows more strongly, with one change of weight. The first pass proposed a
three-line verdict (Learning, Trigger, Owner) written in the agent's reply
before drafting, replacing the closing paragraph of §1 (lines 77 to 80 of
`skills/memory-writing/SKILL.md`, which still reads "Ask 'what is the new
learning?' and keep only the answer"). The full data says that 26 of 52
challenges are the Owner question and 21 the Learning question, with only a few
of the Trigger kind, so the Owner line should come first and require the owner
named from the inventory (the sibling's skill, hook or inbox) and grepped, not
just "no owner found"; Trigger can stay as the third line because "forward
value" was asked 3 times. The skill text already contains each question, was
invoked in 88% of the challenged cases, and the rate did not move across three
edits to the skill (inventory, hub split, commit skill directive), so writing
the lines out in the reply is the only change that makes a skipped check
visible.

Concrete change: in the slot of that paragraph, `Owner:` (artifact or sibling
grepped, by name), `Learning:` (what the next session does differently, one
sentence, not the incident), `Trigger:` (the literal or the task that surfaces
it), then the verdict (discard, relocate, merge, save); a line that cannot be
filled is a discard or relocation and no summary is drafted.
`skills/commit/SKILL.md` gets one sentence: the lines exist in the reply for
each fact before the summary, and stay out of the committed summary. The change
is size-neutral (the skill is 9194 bytes, the hub cap 10000).

What would show it worked, on the same filters: the three labels present in the
assistant text before 90% of shown summaries; challenges of groups A and B at
most 1 in 20 reviews, against 1 in 4 now; no typed `/gitlore:memory-writing`
reread after a summary (it happened 3 times: 751463d2, 850fe098, 69ec83c1);
agent-initiated `rm` before approval rising as a share of discards. If after
about 40 reviews the rate has not moved or the labels appear while the same
groups recur, the cause is not wording and the next candidate is a gate on the
`gitlore-commit` heredoc, not more skill text. The evidence still supports a
try, not a proof: it counts challenges, not the reviews that a challenge would
have saved.

## Error bars: what the detector misses

- How the denominator was found: rounds by two routes, a pattern over assistant
  text (summary markers and approval wording) joined to each commit run, and a
  read of every short human message that follows an assistant message about
  memory and matches challenge wording (216 candidates, read in full). 8 of the
  52 challenged replies (15%) were found only by the second route, so a
  mechanism-only count misses challenges that answer an in-prose proposal.
- Test of the pattern route against exhaustive reading: a random sample (seed 7)
  of 14 of the 149 sessions where an agent wrote under `memory/`, every human
  message read. 19 true reviews; the detector found 14 (74%; a 95% interval of
  about 51 to 88%) and 5 slipped: 3 approvals of a redraft, 1 summary shown as
  one proposed line and committed through F2, 1 proposal asked as a question. 12
  of the sessions held a review and 11 of them had at least one detected. No
  detected round was a false positive in the sample; the reply classification,
  which is mine, has a borderline edge in the 12 "other" replies and in the
  pointers like "see @plan".
- Further misses I can name: sessions before 2026-07-22 that no longer exist;
  any review answered in a session that was not saved; a review whose reply was
  typed in another session; 24 of the 149 memory-writing sessions have no
  detected review, which includes writes that were never reviewed. So 183
  episodes is a floor and about 199 is a fair estimate; the count of 47
  challenged episodes is the better-covered number (the reading route targets
  challenges).
- The "single-fact proposal" row (7) counts only challenged ones, because an
  unchallenged in-prose proposal answered "ok" has no pattern; it is a floor for
  that side.
- Classification of outcome (28 moved, 13 dropped) comes from the agent text and
  tool calls after the reply, not from whether the destination later landed.

## Limits

- Counts per project are small outside gitlore, handoff and sandbox-lies.
- 2026-07 and 2026-08 hold 5 reviews; nothing about those months generalizes.
- The "Owner, Learning, Trigger" wording is mine; my human partner decides the
  final words.

## Figures left unreconciled

Found at the 2026-11-20 review of this report, and not settled against the logs:

- The Summary S1 row's "22 further straggle through later sessions" is not part
  of the 231 reviews: 144 (S1) + 79 (S2) + 8 (found only by reading) = 231.
- "forward value" or "forward relevance" is counted in 2 replies in the
  classification section and "forward value" 3 times in the recommendation.
