# Subagent recall: decision, steps and probes

Decided by my human partner on 2026-11-20 ("Rather than passing file names
around, I would rather have recall and skills work correctly in subagents"; one
line plus a read on demand, not the whole index injected into every subagent).

Status: steps (1) to (6) are done, all on 2026-11-20. What is left is the
unsettled fork question and the unprobed plugin-registered hook below, and the
release that carries the hook.

## Steps in order

1. Done 2026-11-20: every tiered-memory node opens with its own rejected names,
   D32, D33 and D71 split into `docs/references/tier-mount.md`, three move-only
   commits, their medium review pending at the time of writing.
2. Done 2026-11-20, probed on CC 2.1.329 in the same scratch project,
   `claude -p`: a fork fires `SubagentStart` with `agent_type` `fork`, so the
   hook skips that type, since a fork inherits the parent's index; a
   `SendMessage` resume fires the event again with the same `agent_id`, but the
   resumed agent's context held only the first injection's line, so nothing
   doubles. Not settled: whether the fork saw the parent's `MEMORY.md`, since
   the control failed (the parent itself held none of the probe store's index
   under `--settings '{"autoMemoryDirectory":…}'` with `-p`); the docs say a
   fork inherits it.
3. to 5. Done 2026-11-20 as one change: `scripts/cc-hooks/subagent-start.sh`
   under `SubagentStart`, the recall skill and the session-start line made true
   in a subagent, D87 in `docs/references/active-recall.md`, the pin being the
   probe recorded there (an eval of a subagent's recall is the alternative,
   offered and not taken).
6. Done 2026-11-20: three medium review rounds, the last returning only lows;
   the fixes carry a no-line fallback in the recall skill (skip the recall and
   report the line missing).

## Probe findings

Probed on CC 2.1.329 in a scratch project (/tmp/claude/gitlore-probe-subagent,
project-settings hook): a `SubagentStart` hook with no matcher fires for
`general-purpose` and `Explore`; its `additionalContext` reaches the subagent
before its first prompt; stdin carries `agent_id`, `agent_type`, `cwd`,
`session_id`, `transcript_path`, `prompt_id`; `CLAUDE_PROJECT_DIR` is set; a
subagent's context holds the installed skills' descriptions and the `Skill`
tool, and no `MEMORY.md`.

From the Claude Code docs (hooks, sub-agents and memory pages): the main
conversation's auto memory is not loaded into subagents, a fork excepted, and
the event also fires when a subagent is resumed.

Not probed: a hook registered by a plugin rather than project settings.

## Until a release carries the hook

A dispatch brief that wants recall in a subagent carries the store line and says
to Read `<store>/MEMORY.md` first; my human partner's instruction of 2026-11-19
for dispatched agents stands (each brief opens with a `gitlore:recall`, a skill
scan and one batch load, Agent `name` unset, at most 4 running).
