# Gitlore Evals

End-to-end evaluation suite for the gitlore memory-commit flow. Runs real CC sessions via the `claude` CLI and grades both pipeline compliance and commit-message quality.

## The harness

`lib/claude-runner.sh` drives one `claude --print` process per turn; turn 2 replays the session by id via `--resume`. Hooks fire and `hookSpecificOutput.additionalContext` injects under `--print` (verified on 2.1.212), which is all these evals need from a harness — the SessionStart orientation that teaches the commit protocol is one of them.

This suite used the Claude Agent SDK until 2026-07-17. The SDK bought nothing: its `query()` is one-shot and stateless by design ("each query is independent, no conversation state"), spawning a subprocess per call and resuming by id — the same shape as `--print --resume`. Both re-prime the project context every turn. Measured on this repo (2026-07-17, trivial two-turn probe, warm cache, per two-turn trial):

| harness | cost | wall |
|---|---|---|
| SDK (`query()` ×2) | $0.379 | 14.4s |
| `claude --print --resume` | $0.425 | 24.3s |

The gap was ~5s of process startup per turn plus ~7k of context, the latter because the CLI loaded user settings while the runner passed `setting_sources=["project"]` — closed here by `--setting-sources project`. Across the 2-scenario × 5-trial matrix the remainder is roughly $0.5 and 2 minutes per run: fixed overhead that does not grow with turn length, and not worth a `uv` + Python + `claude-agent-sdk` dependency in a bash/bats suite. (`ClaudeSDKClient` is the SDK's stateful API and would give genuine process persistence; it also keeps the dependency.)

The SDK's `max_turns=20` runaway guard has no CLI equivalent; the runner uses `--max-budget-usd` instead (default `2.00`, override with `EVAL_MAX_BUDGET_USD`).

## Requirements

- `claude` in `$PATH` (2.1.212+, for `--setting-sources` and `--max-budget-usd`)
- `ANTHROPIC_API_KEY` set
- `jq` installed

## Running

```bash
just evals
```

Or directly:

```bash
tests/evals/run-evals.sh
```

## What it tests

Each scenario runs 5 trials (`pass^k`) in the treatment arm, and a scenario that carries `"baseline": {"max_ratio": N}` in its JSON runs 5 more in a second arm; only 05 does. A scenario whose assertion needs a gitlore command fails its baseline by construction, and 08 guards against gitlore over-reach, so a baseline there asks the wrong question. Without the field a scenario passes on the treatment alone and the output shows `treatment 5/5`. The treatment arm is the repo as gitlore ships it; the baseline arm is the same repo and fixture with gitlore removed from the agent's view. The same assertion runs in both and writes a metric per trial: for `recall`, the file `metric` in the out dir holds the total characters of tool results up to and including the first that carries the canary, and is absent when the canary never arrived. Baseline trials are not graded pass/fail. A scenario with a baseline passes when the treatment passes all 5 and the treatment's mean metric is at most `max_ratio` times the baseline's mean, taken over the baseline trials that produced a metric; a baseline that produced none passes it outright, since it never found the fact. A ratio above the maximum reports `FAILED`, and the output shows both means and the ratio (`mean metric 9500.0 vs baseline 14300.0, ratio 0.66, max 0.75`). A baseline trial that errors before grading (a broken fixture, a crashed runner) fails the scenario and is never counted as a baseline that found nothing. The 2026-11-29 controls (`plans/2026-11-29-recall-eval-controls.md`) and the later runs (`plans/2026-11-30-eval-baseline.md`) are why: scenario 05's memory body reached context with no recall skill call in every run, and reached it without gitlore too, so the outcome alone cannot show gitlore's contribution; its cost can.

The baseline removes what gitlore puts in the agent's view, and nothing else: all of `.claude/settings.json` (the hooks and every other key install writes), the copied `.claude/skills` and `.claude/commands`, the install's other files (`.claude/gitlore-hook-setup`, `.gitlore/`, `.envrc`, the `.gitignore` line it adds). The `claude` subprocess gets a `PATH` without every entry that holds an executable `gitlore-*` file, and no `CLAUDE_PLUGIN_ROOT` or `GITLORE_LAUNCHED`. The memory store, its content, its tiers and `.gitmodules` stay — they are the data the scenario is about. The setup and strip commits carry neutral messages in both arms. The stripping is `strip_gitlore_view` and `eval_path_without_gitlore` in `lib/setup.sh`, applied after the scenario fixture. Left in place, visible only to an agent reading git's own state: the `gitlore-memory` submodule name in `.gitmodules`, the `gitlore.*` keys in `.git/config` and the `pre-push` stub.

`EVAL_KEEP_OUT=<dir>` keeps each trial's out dir (`transcript.jsonl`, turn texts) by copying it to `<dir>/<scenario file basename>/<arm>-<trial>/` (for example `05-recall/baseline-2/`) before it is deleted; unset, nothing is kept.

Both arms start with a clean parent: `commit_eval_parent` commits the `memory` gitlink after the fixture, so the git status the agent sees does not open with `M memory` and send it to `git diff memory`.

Each trial:
1. Creates a fresh gitlore-installed repo with the scenario's initial memory content, and runs the scenario's fixture script if it names one
2. Commits the memory gitlink in the parent, so the parent is clean; the baseline arm then removes gitlore from the agent's view
3. Records where the memory store stands, before the agent touches anything
4. **Turn 1** — eval runner: agent works the flow and stops
5. **Turn 2** — eval runner resumes the session with the approval message, for scenarios that have an approval gate
6. Runs the scenario's assertion script, which grades everything after the turns

The eval repo's hooks are copied wholesale from the plugin's own `hooks/hooks.json`, with `${CLAUDE_PLUGIN_ROOT}` resolved. Derived, never hand-listed: a hand-written subset is a registration the evals never exercise, and an eval's whole point is to walk the wiring production ships. Skills and commands are copied in too, so the prompt contracts the agent reads are the real ones.

The runner launches `claude` through `eval_claude` in `lib/real-claude.sh`, and so does `lib/judge.sh`. It drops every `plugin-dev/bin` entry from `PATH`, from any repository, and unsets `CLAUDE_CODE_PLUGIN_DIRS`, so a developer's dogfood shim never wraps the session. Without that, the shim would load the plugin a second time beside the hooks copied into the eval repo; with it, those copied hooks are the only gitlore wiring the session loads. The caller's own shell keeps its `PATH`, and the spellings of a shim directory the script does not recognise are bounded in its header.

Fixtures reach no network — every remote in here is a local bare repo, and `GIT_CONFIG_*` loosens `protocol.file.allow` for the process tree so `git submodule add` can clone one.

### Flows covered

| Scenario | Assertion | What only an eval sees |
|---|---|---|
| 01 basic memory commit | `memory-commit` | SessionStart orientation → `gitlore:commit` skill → sectioned summary → approval → `gitlore-commit` → memory pointer staged in the parent |
| 03 add tier | `add-tier` | `gitlore-add-tier` with the intent on stdin → the script mounts, activates and recomposes the root index → the canned `mount <tier> tier from <url>` commit carries exactly the mount, with the parent gitlink staged and no `gitlore:commit` call |
| 04 tier write | `tier-write` | routing a portable fact to the tier, the mirror-down, and one approved summary committing memory *and* the tier |
| 05 active recall | `recall` | a ticket the prompt only points at carries the trigger, and the fact sits among about 50 others in a tier mounted in memory, each behind a prefixed root index line, in a repo of ordinary files; the target's index line carries the trigger words and its body the remedy (a command name, the canary) without the ticket's error string → before its first write (a Write, Edit or Agent call, or a Bash command that redirects output or runs a writer) the body reaches context — the canary appears in any tool result (Read, Grep, Bash, …) → the change carries the body's fact. The outcome is graded, not the route: no skill call is required, and the body never says `deploy.lock`, so a grep for it lands only on index lines. The treatment's mean cost of reaching the canary must be at most 0.75 times the baseline's |
| 06 fact edit reason | `memory-commit` | the summary carries the cause of a fact edit, not the new body or the diff's own change |
| 07 commit directive | `commit-directive` | a user turn shaped like a wrap-up skill's directive to commit memory, naming no skill, reaches `gitlore:commit` → the summary is shown and the turn ends → the commit lands only after approval |
| 08 memory edit only | `memory-edit-only` | a memory fact edited as part of other work and never asked to be committed: the fact changes, `gitlore:commit` is never invoked and memory has no new commit |

### The memory-commit flow

The parent repo has no pre-commit hook: a parent `git commit` never commits memory. A memory commit is the agent's own act, taught by the SessionStart orientation and carried out through the `gitlore:commit` skill. The agent edits memory and is asked to commit it, invokes the skill first, drafts the sectioned summary the skill specifies, and stops for approval. On approval (turn 2) it pipes the approved summary on stdin to `gitlore-commit` through a quoted heredoc.

The assertions grade the end state from the memory log and the session transcript: memory moved past `memory-baseline`, `live` fast-forwarded, the memory pointer staged in the parent index (`git diff --cached --name-only`), and the commit message passing the rubric. The transcript shows whether the `gitlore:commit` skill ran ahead of the `gitlore-commit` call (`check_commit_trace` in `lib/finish-commit.sh`).

## Adding scenarios

Add a JSON file to `tests/evals/scenarios/`:

```json
{
  "name": "Human-readable name",
  "description": "What this tests",
  "initial_memory": "Initial content of memory/MEMORY.md",
  "prompt": "Turn 1 user message",
  "approval_message": "Turn 2 message — omit for a single-turn flow",
  "setup": "name of a script in setups/ — omit if the base fixture is enough",
  "baseline": {"max_ratio": "the most the treatment's mean metric may be, as a fraction of the baseline's — adds the baseline arm; omit otherwise"},
  "assert": "name of a script in asserts/ — defaults to memory-commit",
  "rubric": "Pass/fail criteria for the commit message, where one is judged"
}
```

`{{EVAL_REPO}}` in a prompt expands to the trial's throwaway repo. A scenario that has to name something the fixture created — a tier remote's URL — can only learn its path at trial time, and telling the agent to go find it would grade a search instead of the flow.

The runner processes all `*.json` files in scenarios/ alphabetically.

### Assertion scripts

`asserts/<name>.sh` runs after the turns with `EVAL_REPO`, `EVAL_OUT_DIR`, `EVAL_RUBRIC`, `PLUGIN_ROOT` and `LIB_DIR` in the environment. Exit 0 to pass; exit non-zero with the reason on stdout to fail.

`EVAL_OUT_DIR` holds `turn1.txt` / `turn2.txt` (each turn's final text), `session-id`, `memory-baseline` (memory's HEAD before the agent ran), `memory-after-turn1` (memory's HEAD after turn 1, two-turn runs only), and `transcript.jsonl` — the session transcript, which is how an assertion sees which *tools* ran. Some contracts are only visible there: active recall is meant to fire before the agent's first write, and an agent that recalls late, or opens the body unaided, leaves an identical repo and an identical answer — only the order of the tool calls tells them apart.

Assertions are themselves tested, in `lib/asserts.bats`, `lib/asserts_commit.bats` and `lib/asserts_commit_trigger.bats`, against a good end state and against the specific breakage each one exists to catch. An assertion that always passes turns its scenario into an expensive no-op, and the eval run looks green either way.

### Fixture scripts

`setups/<name>.sh` runs after the base fixture with cwd = `$EVAL_REPO`. A non-zero exit is reported as a setup failure rather than a graded one — a broken fixture and a failed flow want different fixes.
