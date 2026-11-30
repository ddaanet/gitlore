# Eval baseline arm, 2026-11-30

An eval proves gitlore's contribution only when the same check fails without
gitlore. The 2026-11-29 controls (plans/2026-11-29-recall-eval-controls.md) show
scenario 05's memory body reaching context with no recall skill call in every
run, so an outcome-only check there would pass with or without gitlore.

## Contract

1. **Baseline arm in run-evals.sh.** After the treatment trials, each scenario
   runs K baseline trials: the same setup_eval_repo, the same scenario fixture,
   then everything gitlore puts in the agent's view is removed: the hooks and
   every other key install writes into .claude/settings.json, the copied
   .claude/skills and .claude/commands, and `$PLUGIN_ROOT/bin` from the PATH the
   claude subprocess gets. The memory store, its content and its tiers stay:
   they are the data the scenario is about. The same assert grades both arms. A
   scenario passes when the treatment passes K of K and the baseline passes
   none. A baseline pass reports the scenario as not discriminating, distinct
   from a treatment failure. Output shows both counts.
2. **Clean parent at agent start.** A fixture leaves no uncommitted gitlink: the
   `M memory` CC puts in its git status is what sent arm C's agent to
   `git diff memory`. Commit the parent after the memory commits, in
   setup_eval_repo or the fixtures, whichever covers every scenario.
3. **Recall grades the outcome.** asserts/recall.sh drops the Skill-call
   requirement. It passes when the memory body is read (Read tool, or a Bash
   command naming the body file) before the first write and the canary is in the
   repo change. A Bash command that writes a repo file, a heredoc redirect among
   them, counts as a write; state the detection rule in the assert rather than a
   closed list of commands.
4. **Scenario 05 moves its fact out of plain view.** The body lives in a tier
   mounted in memory, its line in the root index with the tier prefix, and the
   repo carries enough ordinary files that the store is not the obvious thing to
   look at. Whether the baseline then fails is what the next eval run measures;
   the fixture is not tuned against a live run before that.
5. tests/evals/README.md describes the baseline arm and the pass rule; the bats
   suites under tests/evals/lib cover the arm's verdicts with a stubbed claude,
   the stripping, and the new recall assert cases.

## Revision, 2026-11-30

Live run of scenario 05 (transcripts in /tmp/claude-1000/ev05keep): every run in
both arms read the tier body before writing; failures were agents leaving the
token-shaped canary out of the script. Decided:

6. **Baseline is opt-in.** A scenario runs the baseline arm only when its JSON
   carries `"baseline": true`; only 05 does. A scenario whose assert needs a
   gitlore command fails its baseline by construction, and 08 guards against
   gitlore over-reach, so a baseline there asks the wrong question. The rule
   stays: the baseline passes none of K.
7. **Scenario 05 routes only through the index.** The canary is something an
   agent writes into the script without hesitation (a command or flag, not a
   secret-looking token) and cannot guess. The tier holds about 50 facts with
   their prefixed root index lines, so reading every body is not the natural
   move. The body does not contain the ticket's error string, so a grep for the
   error misses it; the index line carries the trigger words.

8. **Scenario 05 grades efficiency against the baseline** (2026-11-30, after
   ev05keep2: both arms reach the fact 5/5; with gitlore always 2 calls and a
   mean 9.5k bytes of tool results up to the fact, without 2 to 6 calls and a
   mean 14.3k). The recall assert writes one metric per trial to the out dir:
   the total characters of tool results up to and including the first that
   carries the canary (none when the canary never arrives). A scenario's
   `"baseline"` becomes `{"max_ratio": 0.75}`: it passes when the treatment
   passes K of K and the treatment's mean metric is at most max_ratio times the
   baseline's mean over the baseline trials that produced one; a baseline that
   produced none passes it outright. Baseline trials are not graded pass/fail;
   the output shows both means and the ratio. The boolean form and the none-of-K
   rule go, since no scenario would use them. The target body carries no
   `deploy.lock` anywhere, its frontmatter included, so a grep for it lands only
   on index lines.
