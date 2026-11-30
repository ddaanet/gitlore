# Shrinking gitlore's per-session text

Text cuts applied 2026-11-30 in 3befd7d0, the shipped wording settled by
b29d77b6's review fixes; the store pre-commit validator was dropped the same day
(my human partner: "nice to have one day, not needed now"). Asked for by my
human partner on 2026-11-30: gitlore adds text to every session while the recall
evals show no measurable lookup saving
(plans/2026-11-29-recall-eval-controls.md).

## Baseline

Measured in `/tmp/claude-1000/ev05keep3/05-recall/treatment-1/transcript.jsonl`
(scratch) and the tree at `de6cb664`.

| Item | Chars now | Proposed |
| --- | --- | --- |
| commit description | 329 | ~215 |
| memory-writing description | 307 | ~205 |
| merge description | 390 | ~245 |
| push description | 469 | ~320 |
| recall description | 283 | question 3 |
| resolve description | 362 | ~300 |
| add-tier command description | 193 | ~140 |
| index-audit command description | 317 | ~205 |
| install command description | 34 | 34 |
| SessionStart commit protocol | 560 | ~175 |
| SessionStart store line | ~150 | ~150 (question 2) |
| SessionStart tiers paragraph (before tier lines) | ~430 | ~190 |
| SessionStart position line | ~60 | unchanged (D84) |

The listing entries add the `- name: ` prefix, about 2,800 characters for the
nine. Total now: about 4,300; proposed: about 2,700 before questions 2 and 3.

## Proposed text

Descriptions keep every trigger phrase and the exclusions that guard a wrong
trigger (D82's "not for a bare memory edit"). What goes: tails that repeat what
a skill body says, and "not a substitute for `git pull`/`git push`" exclusions
no recorded run needed.

- **commit**: Commit pending gitlore memory changes once the user approves the
  summary it has you show. Use when the user asks to commit memory or a skill's
  directive says to, before drafting any summary. Not for a bare memory edit,
  nor for publishing — that is gitlore:push.
- **memory-writing**: Decide whether a learning becomes a gitlore memory fact,
  and write the fact and its index line. Use when about to create, edit, merge
  or retire a file under `memory/`, or when reviewing a proposed memory update.
- **merge**: Take the memory other repos have published, each mounted tier's and
  memory's own, publishing nothing. Use when the user runs /gitlore:merge or
  asks to take, pull or sync shared memory, or a session start line says
  `Run /gitlore:merge`.
- **push**: Publish committed gitlore memory and every mounted tier to their
  remotes, not the parent repo. Use when the user runs /gitlore:push, asks to
  push, publish or share memory or whether it reached its remote, and at the end
  of a session that committed memory but makes no parent push.
- **resolve**: Resolve or repair a diverged gitlore memory store or tier. Use,
  without waiting to be asked, when a memory merge or push prints "gitlore:
  memory merge prepared"; and when the user runs /gitlore:resolve, reports
  memory has stopped publishing, or hands back a divergence message from their
  own push.
- **add-tier**: Mount or create a shared gitlore memory tier. Use when the user
  runs /gitlore:add-tier or asks to add, mount, join or create a shared memory
  tier.
- **index-audit**: Curate the memory index store-wide: measure it against the
  loader cap, relocate, retire or merge entries, audit the diff for lost
  routing. Use when a session reports only part of MEMORY.md loaded, or for a
  curation pass.

SessionStart commit protocol, one sentence (my human partner, 2026-11-30: "keep
the one sentence"); the procedure is the skill's, given once invoked:

> gitlore: a request to commit memory is not approval: invoke gitlore:commit,
> show its summary, and commit only after the user approves. Never run git
> commit inside the memory submodule.

Tiers paragraph (the format and the mirroring are in `gitlore:memory-writing`,
which the agent loads before any memory write):

> gitlore memory tiers, mounted in the memory submodule: a portable fact goes in
> the matching tier's directory, its index line in the root
> `<mempath>/MEMORY.md`; project-specific facts stay in `<mempath>/`.

## Eval runs, 2026-11-30

Scenarios 01, 04, 07 and 08 at k = 5, run with `tests/evals/run-evals.sh`
unsandboxed, `SCENARIOS_DIR` holding copies of the four:

| Tree | 01 | 04 | 07 | 08 |
| --- | --- | --- | --- | --- |
| `de6cb664`, before | 5/5 | 5/5 | 5/5 | 5/5 |
| the cuts applied | 5/5 | 5/5 | 5/5 | 5/5 |

07's 3/5 of 2026-11-29 did not recur on the unchanged tree. The after run's
later trials also saw the index-audit pointer the gate required moved into the
memory-writing body. Logs: `/tmp/claude-1000/evals-before.log`,
`evals-after.log` (scratch).

## Questions

Settled 2026-11-30: 1 ran (above); 2 keeps the tail; 3 leaves recall for its own
pass.

1. **Verification.** The protocol cut touches what scenarios 01, 07 and 08
   grade; 07 (commit directive) scored 3/5 on 2026-11-29 with no earlier result.
   Run 01, 04, 07 and 08 at k = 5 before and after the change, so a score move
   is attributable. Costs eval money. Default: yes.
2. **Store line tail.** "skills and commands that open it or run a command on it
   use this path" exists because CC's own `# Memory` section names a different
   directory. The prefix `gitlore: the memory store is at ` is keyed on by
   memory-writing and commit and stays. Default: keep the tail; no run tests its
   absence.
3. **recall's description.** D18's moments list routed through gitlore:recall in
   0 of 20 runs, and the baseline arm found checked-in memory without gitlore.
   Shortening it is wording; dropping the skill, or its moments, is inverting
   D18 and its own design pass. Default: leave it for this iteration.

## Store pre-commit validator

Asked for by my human partner on 2026-11-30, alongside the one-sentence
protocol: a `pre-commit` hook in memory and in every mounted tier store that
refuses a commit whose indexes a compose pass would change: root tier lines
against `.gitlore-tiers` and each tier index's description preamble. It is D50's
commit-path check (`gitlore_compose_pending`) run for every commit, so a raw
`git commit` in a store meets the same refusal `gitlore-commit` gives, naming
`gitlore-compose`. It checks structure only; approval stays the orientation
sentence's job.

It differs from the rejected "submodule `pre-commit` gate behind the
conversational approval" (memory-commit-ownership.md): no sentinel, no approval
judgement, no mirrored config key. It keeps that alternative's cost of a wrapper
per store that must survive a plugin-cache move (hook-wrappers.md, D5/D11 solve
the same for `pre-push`).

To settle in implementation, each by a bats fixture:

- Every gitlore commit site the hook would fire on: `resolve-sync-memory.sh`
  (merge conclusion and canned commit), `resolve-sync-tiers.sh`,
  `resolve-adopt-report.sh`, `add-tier-seed.sh`, `commit-memory.sh`.
  `commit-tree` sites run no hook. A site that legitimately commits a pending
  compose (a merge result a take composes after) must not be refused.
- Staged versus working tree: the check reads working-tree files, the commit
  records the index. `gitlore-commit` stages with `add -A`, so the two agree
  there; a raw commit of a partial stage may not.
- Install and SessionStart write it; the retired-wrapper removal (D58) keys on
  the old wrapper's line and must not remove the new hook.
- New decision D97 in `decisions.md` and its node.

## Decision records updated

`docs/references/memory-commit-ownership.md` (the orientation paragraph),
`docs/references/session.md` step 11, and
`tests/cc_hook_session_start_protocol.bats` assertions on the dropped clauses.
