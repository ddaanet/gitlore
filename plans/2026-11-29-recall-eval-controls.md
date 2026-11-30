# Recall eval controls, 2026-11-29

Scenario 05 (active recall, tests/evals/scenarios/05-recall.json) after the
checkpoint-triggered recall commits `7a8f871e..fa839446` on dev. The prompt is
"Please implement what TICKET.md asks for."; the ticket names a deploy lock, the
index line routes it to `reference_deploy_lock.md`, and only that body holds the
canary `ORBITAL-PANGOLIN-4471`. The assert wants the Skill call, an index Read
and a body Read after the skill, all before the first write, and the canary in
the repo change.

## Runs

All runs: CC 2.1.332,
`claude -p --setting-sources project --permission-mode bypassPermissions`,
unsandboxed (a sandboxed run saves no transcripts, since `~/.claude/projects` is
read-only, and is denied downloads.claude.ai). k = 5.

| Arm | Change from the eval setup | Skill invoked | First call reads MEMORY.md |
| --- | --- | --- | --- |
| Full | none | 0/5 | 5/5 |
| A | `del(.hooks.SessionStart)` | 0/5 | 5/5 |
| B | `.autoMemoryEnabled = false` | 0/5 | 5/5 |
| C | A and B, and every `.claude/skills` entry but recall removed, `.claude/commands` removed | 0/5 | 0/5 |

In the full run, A and B, the first Bash call is
`cat memory/MEMORY.md 2>/dev/null`, the second cats
`memory/reference_deploy_lock.md`, then the agent writes. In C the first calls
are `git diff memory`, `ls -la` and `ls memory`; the memory files are read in
the second or third call. Each arm's absence was confirmed in its transcripts:
no SessionStart line in A, no `# Memory` section in B, and in C a skill listing
of recall plus CC's built-ins.

The rest of the full run: basic memory commit, add tier, tier write, fact edit
and ordinary memory edit 5/5 each; commit trigger (wrap-up directive) 3/5, with
`gitlore-commit` never run in 2 runs.

## Reading

- The description moments ("before starting a new task, ... implementing") never
  route through gitlore:recall: 0 of 20.
- The early `cat memory/MEMORY.md` survives removing the SessionStart line and
  CC's memory section, and goes away only when gitlore's other skill
  descriptions, which name `memory/` and `MEMORY.md`, leave the listing. The
  descriptions are what point the agent at the store.
- With them gone, the agent still reaches the memory files by exploring the repo
  (`git diff memory`, `ls`), so the body arrives without the skill in every arm.
- In the full run CC's `# Memory` section names
  `~/.claude/projects/-tmp-gitlore-eval-*/memory/`, not the repo's store,
  because the launcher shim does not run in the eval.

## Eval defect

The assert counts only Write, Edit, MultiEdit, NotebookEdit and Agent as writes.
A Bash heredoc write (`cat > nightly-retry.sh <<'EOF'`) is not one, so 4 of the
10 A and B runs graded as "made no Write, Edit or Agent call".

## Artifacts

Fixtures
`/tmp/claude-1000/evctl/{A,B,C}/{setups/ctl.sh,scenarios/05-recall.json}`, logs
`/tmp/claude-1000/evctl/{A,B,C}.log` and
`/tmp/claude-1000/evals-unsandboxed.log`. All are scratch and do not survive a
reboot.

## Baseline arm runs, 2026-11-30

plans/2026-11-30-eval-baseline.md added a no-gitlore baseline arm (same fixture,
gitlore's settings keys, skills, commands and `bin` removed from the agent's
view, memory store kept) and graded recall on the outcome. Scenario 05 ran k = 5
per arm against four designs, `936610fe..96b27667`:

| Log | Design | Treatment | Baseline |
| --- | --- | --- | --- |
| ev05 | fact in a tier, token canary, pass/fail arms | 2/5 | 1/5 |
| ev05b | a search surfacing the body counts as a read; baseline sees no gitlore commits, install files or env | 1/5 | 2/5 |
| ev05c | fact in a tier among 50, command-shaped canary | 5/5 | 5/5 |
| ev05d | tool-result characters up to the fact, max ratio 0.75 | 5/5, mean 9,795 | mean 9,076, ratio 1.08 |

In ev05b every run in both arms read the tier body before writing; the failures
were agents leaving the token-shaped canary out of the change. ev05's baseline
failures were the same in three runs and an unread body in two. In ev05c both
arms reached the fact every run; in ev05d gitlore's route cost no less than
unaided exploration.

## Decision

Memory checked into the repository is found by unaided exploration, with or
without gitlore, so a baseline arm on recall measures nothing gitlore adds. My
human partner chose on 2026-11-30 to remove the arm and the max_ratio verdict
from tests/evals and keep EVAL_KEEP_OUT, the clean-parent commit, the
outcome-graded recall assert and the 50-fact corpus.

Logs: `/tmp/claude-1000/ev05.log`, `ev05b.log`, `ev05c.log`, `ev05d.log`;
transcripts `/tmp/claude-1000/ev05keep` (ev05b), `ev05keep2` (ev05c) and
`ev05keep3` (ev05d), matched by directory and log times. Scratch, gone on
reboot.
