# Active recall — decisions D18, D87

Why active recall is a skill the agent runs itself and not a hook that injects
the bodies: a fact whose trigger appears mid-task has no path into context under
the native classifier, and the two channels that could deliver it for the agent,
a hook's `additionalContext` and a denied write, each fail on a measured count.
Read it when changing `skills/recall/SKILL.md`, weighing a hook that would serve
memory bodies, or changing what a subagent is told about the store (D87). The
platform behaviours that make the agent's `Read` the only route are measured
here; the retrieval mechanism they sit against is in
[cc-memory-retrieval.md](cc-memory-retrieval.md).

- Recall — **D18** active recall is a skill the agent runs itself, with no hook
  and no state
- Subagents — **D87** a `SubagentStart` hook tells every subagent except a fork
  where the store is and that its index is not loaded there

---

**D18 — Active recall: a skill the agent runs itself, with no hook and no
state**

CC's native recall runs a per-query classifier against the **user prompt**,
returns at most five files it is certain about, and is instructed not to
re-select within a conversation. A fact whose trigger only appears *mid-task* —
a git rejection string, a `2>/dev/null` in a file just opened, an empty
`$TMPDIR` — therefore has no path into context. Closing that gap is FR16. At
2.1.258 the native path is additionally gated behind `tengu_moth_copse` or
`CLAUDE_MEMORY_STORES`, off by default, and delivers as a `relevant_memories`
attachment rather than a Read (`cc-memory-retrieval.md`); the gap is the same
either way.

**The whole mechanism is `skills/recall/SKILL.md`.** Decide from the index
already in context with **no tool calls**, matching the installed skills'
descriptions — a second routing table, also in context — as well; select at most
five entries; then `Read` those bodies, and load any matched skill, in a single
batch. Nothing else — no request file, no hook, no ledger, no reset. The skill
is invoked by the user, by the agent when it notices a trigger, or — the
load-bearing case — by another skill at a checkpoint it prescribes.

**Why the agent reads, rather than a hook reading for it.** No hook output field
can inject a `tool_use` or force a `Read` — verified against the shipped binary
(2.1.217), where `injectToolCall`/`requestTool`/`forceRead`/`forceToolUse` have
zero occurrences while `additionalContext` has 180. The choice is
hook-emits-*bytes* against hook-emits-a-*directive*, and bytes lose on two
measured counts. **Truncation:** a large `additionalContext` is not delivered
whole — at 15.6KB the harness wrote it to a
`tool-results/…-additionalContext.txt` file and inlined a ~2KB preview, while 57
of this store's 122 bodies exceed 2KB on their own (mean 3.2KB, largest 19KB),
so a five-entry fetch delivers a fraction of itself and leaves the agent chasing
a pointer. **Editability:** injected text does not register in the file-read
ledger, which is keyed off actual `Read` calls, so an `Edit` on a recalled
memory fails until the agent Reads it anyway — paying for the same body twice on
exactly the path that matters most, since a memory worth recalling mid-task is
often one about to be corrected. A `Read` costs a second round trip and has
neither problem.

**What that gives up: unconditional delivery.** Injected bytes arrived whether
the agent cooperated or not; a directive can be deferred, and mid-task — when
the agent is busy — is both when deferral is likely and the condition recall
exists for. **On non-compliance nothing arrives and nothing reports it.**
Accepted rather than mitigated: the machinery that bought unconditional delivery
(an IPC file, a validating resolver, a content-addressed ledger, two reset
events) was buying delivery of a truncated payload that still had to be re-read
before it could be edited. Detecting a skipped recall is a separate problem from
serving one, and gating the agent into the checkpoint is rejected below on its
own merits.

**Selection discipline is instruction, not enforcement.** The cap of five,
"unsure means no", "an empty selection is a real answer", and matching on what
the task is *about* rather than on keyword overlap are prose in the skill body,
adapted from the prompt CC gives its own memory-selection classifier — the same
judgement, over the same evidence, made by a subagent there and inline here. A
resolver could enforce the count and reject a bad path; it could never make the
selection good, which is the part that matters. No ledger either: the agent sees
its own context, and a body it already Read is visible in the transcript.

**Index as routing table.** The premise the skill rests on: an index line
carries the *trigger keywords* so read-or-skip can be decided from it, not the
fact itself. Always-on directives were moved out of `MEMORY.md` to `CLAUDE.md`
and path-scoped `.claude/rules/`, whose `paths:` frontmatter fires on reading a
matching file — native harness support for the same mid-task-trigger problem,
along the file-path dimension.

**D87 — A `SubagentStart` hook tells every subagent where the store is**

A subagent's context holds the installed skills' descriptions and the `Skill`
tool, and no `MEMORY.md`, no harness memory section and no SessionStart output.
The recall skill's "decide from the index you already hold" therefore had
nothing to decide from, and its store path, taken from the SessionStart line,
was absent too.

`scripts/cc-hooks/subagent-start.sh` answers every `SubagentStart` with one
`additionalContext` line:
`gitlore: the memory store is at <store>; its index, <store>/MEMORY.md, is not loaded in this agent: read it once before a recall. Skills and commands that open the store or run a command on it use this path.`
The skill reads the index once, then decides as in D18; the same line is the
absolute path D85 asks for. A subagent whose context carries no such line, as
where the hook did not fire, skips the recall rather than deriving the path,
carries on with its task, and says in its report that the line was missing. The
root is `CLAUDE_PROJECT_DIR`, not the payload's `cwd`, because a worktree
subagent's `cwd` is its worktree. The hook emits nothing for `agent_type`
`fork`, which inherits the parent's context, and nothing where gitlore is not
enabled. A `SendMessage` resume fires the event again with the same `agent_id`
and the hook emits the line again, doing no dedup of its own: Claude Code, as
probed on 2.1.329, keeps only the first injection in the resumed agent's
context.

Probed on CC 2.1.329 in a scratch project with a project-settings hook, under
`claude -p`: a `SubagentStart` hook with no matcher fires for `general-purpose`,
`Explore` and a fork, whose `agent_type` is `fork`; its `additionalContext`
reaches the subagent before its first prompt; stdin carries `agent_id`,
`agent_type`, `cwd`, `session_id`, `transcript_path` and `prompt_id`;
`CLAUDE_PROJECT_DIR` is set; a `SendMessage` resume fires the event again with
the same `agent_id`, and the resumed agent's context holds only the first
injection's line. Not probed: a hook registered by a plugin rather than project
settings, and whether a fork sees the parent's `MEMORY.md` (the control failed;
the Claude Code docs say a fork inherits auto memory).

## Rejected alternatives

**Hook-side injection of the bodies**, from a request file the agent writes:
`.claude/gitlore-recall` listing up to five store-relative paths, a
`PostToolBatch` hook validating and resolving it, and a content-addressed ledger
so a body already in context was never sent twice. It delivers unconditionally,
which a directive cannot — but `additionalContext` spills past ~2KB into a
pointer file, and injected bytes never satisfy the `Read`-before-`Edit` ledger,
so the common case (recall a fact, then correct it) paid for the body twice and
the large case delivered a preview. The validation, the ledger and its two reset
events existed only to serve that channel; the selection judgement they
surrounded was always the agent's (D18).

**A `PreToolUse` deny on the first durable write of an episode,** forcing a
recall decision before the agent may write. Making a denial the *normal* control
flow spends a turn on every editing episode forever and trains the agent to read
denials as routine, corroding the channel that should mean stop. Arming it at
`UserPromptSubmit` is worse still: it duplicates the native classifier that
already fires there. The obligation lives in the calling skill's flow instead
(D18).

**The store line carried by each dispatch prompt.** The dispatcher pastes the
line into every subagent prompt and a subagent with none ends its turn asking
for it. It depends on every dispatching skill and every human-written prompt
remembering to, and a prompt that forgets costs a turn and a round trip; the
hook supplies the line to every subagent whoever dispatched it, with nothing to
remember (D87).

**The whole index injected into every subagent.** The index is the largest
always-loaded text in a session, and most subagents never recall: injecting it
charges every dispatch for a lookup few make, and the injected copy sits in the
context of every agent a fan-out starts. One line naming the store and the file
costs the few tokens of the line, and an agent that needs a recall reads the
index once (D87).
