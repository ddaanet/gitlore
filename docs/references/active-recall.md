# Active recall — decisions D18, D87, D92

Why active recall is a skill the agent runs itself, at moments its own work
crosses, and not a hook that injects the bodies: a fact the user's prompt never
names has no path into context under the native classifier, and the two channels
that could deliver it for the agent, a hook's `additionalContext` and a denied
write, each fail on a measured count. Read it when changing
`skills/recall/SKILL.md`, weighing a hook that would serve memory bodies,
changing what a subagent is told about the store (D87), or changing how many
times a session reads the index (D92). The platform behaviours that make the
agent's `Read` the only route are measured here; the retrieval mechanism they
sit against is in
[cc-memory-retrieval.md](cc-memory-retrieval.md).

- Recall — **D18** active recall is a skill the agent runs itself, before
  starting a new task, writing a plan, implementing, writing tests, reviewing or
  dispatching, and on the user's request, with no hook and no state
- Subagents — **D87** a `SubagentStart` hook tells every subagent except a fork
  where the store and its index are, the index to be read once before a recall
  unless already in context
- The index once per session — **D92** a recall decides from the index copy in
  context, and Reads the index once where no whole copy is

---

**D18 — Active recall: a skill the agent runs itself, with no hook and no
state**

CC's native recall runs a per-query classifier against the **user prompt**,
returns at most five files it is certain about, and is instructed not to
re-select within a conversation. A fact the prompt never names but the work
needs — the git rejection string a push is about to meet, the `2>/dev/null`
convention of a file about to be edited, an empty `$TMPDIR` under the sandbox —
therefore has no path into context. Closing that gap is FR16. At 2.1.258 the
native path is additionally gated behind `tengu_moth_copse` or
`CLAUDE_MEMORY_STORES`, off by default, and delivers as a `relevant_memories`
attachment rather than a Read (`cc-memory-retrieval.md`); the same switch
decides whether Claude Code preloads `MEMORY.md` (D92). The gap is the same
either way: a preloaded index holds trigger lines, not bodies.

**Recall fires at moments the agent crosses in its own work**: before starting a
new task, before writing a plan, before implementing, before writing tests,
before reviewing and before dispatching. Each is a point where the task at hand
is known and the next act would use what memory holds, and each is crossed
whatever the context holds, so the agent can tell it has reached one without the
index in front of it; a recall with no whole index in context reads it (D92).
The match is against what the task is about and what the session has shown — a
tool result, a file, the user's words — so a symptom met before the moment still
routes.

**The whole mechanism is `skills/recall/SKILL.md`.** Decide from the index — the
copy in context, or one Read where there is none (D92) — with
**no further tool calls**, matching the installed skills' descriptions — a
second routing table, also in context — as well; select at most five entries;
then `Read` those bodies, and load any matched skill, in a single batch. Nothing
else — no request file, no hook, no ledger, no reset. The skill is invoked by
the agent at one of the six moments — a skill whose flow crosses one may name it
there — and by the user on request.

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
exactly the path that matters most, since a memory worth recalling before
implementing is often one about to be corrected. A `Read` costs a second round
trip and has neither problem.

**What that gives up: unconditional delivery.** Injected bytes arrived whether
the agent cooperated or not; a directive can be deferred, and the moments recall
fires at — the agent about to plan, implement or dispatch — are when it is most
intent on getting on.
**On non-compliance nothing arrives and nothing reports it.** Accepted rather
than mitigated: the machinery that bought unconditional delivery (an IPC file, a
validating resolver, a content-addressed ledger, two reset events) was buying
delivery of a truncated payload that still had to be re-read before it could be
edited. Detecting a skipped recall is a separate problem from serving one, and
gating the agent into the checkpoint is rejected below on its own merits.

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
matching file — native harness support for delivering a fact when the work
reaches it, along the file-path dimension.

**D87 — A `SubagentStart` hook tells every subagent where the store is**

A subagent's context holds the installed skills' descriptions and the `Skill`
tool, and no SessionStart output, so the store path every recall's Reads need,
which a main session takes from the SessionStart line, is absent. Whether it
holds `MEMORY.md` depends on the switch D92 describes: a `general-purpose`
subagent gets its own preloaded copy by default, and none with
`CLAUDE_MEMORY_STORES` set. The hook sees the variable but not the server-side
flag that has the same effect, so its line states a condition the agent checks
against its own context instead of asserting either case.

`scripts/cc-hooks/subagent-start.sh` answers every `SubagentStart` with one
`additionalContext` line:
`gitlore: the memory store is at <store>; its index is <store>/MEMORY.md: read it once before a recall, unless the whole index is already in your context. Skills and commands that open the store or run a command on it use this path.`
The skill then decides as in D18; the same line is the absolute path D85 asks
for. A subagent whose context carries no store line, neither this one nor the
SessionStart line a fork inherits, as where the hook did not fire, skips the
recall rather than deriving the path, carries on with its task, and says in its
report that the line was missing. The root is `CLAUDE_PROJECT_DIR`, not the
payload's `cwd`, because a worktree subagent's `cwd` is its worktree. The hook
emits nothing for `agent_type` `fork`, which inherits the parent's context, and
nothing where gitlore is not enabled. A `SendMessage` resume fires the event
again with the same `agent_id` and the hook emits the line again, doing no dedup
of its own: Claude Code, as probed on 2.1.329, keeps only the first injection in
the resumed agent's context.

Probed on CC 2.1.329 in a scratch project with a project-settings hook, under
`claude -p`: a `SubagentStart` hook with no matcher fires for `general-purpose`,
`Explore` and a fork, whose `agent_type` is `fork`; its `additionalContext`
reaches the subagent before its first prompt; stdin carries `agent_id`,
`agent_type`, `cwd`, `session_id`, `transcript_path` and `prompt_id`;
`CLAUDE_PROJECT_DIR` is set; a `SendMessage` resume fires the event again with
the same `agent_id`, and the resumed agent's context holds only the first
injection's line.

Probed on CC 2.1.332 in this repository under `claude -p`, the plugin loaded
with `--plugin-dir`: the plugin-registered hook fires the same way (the debug
log names it `plugin gitlore@inline`), and a `general-purpose` subagent quotes
its line from its context. A fork, for which the hook emits nothing, quotes the
parent's SessionStart line (D85) and no D87 line, so it meets D92's question
with the store path in hand. That run's parent held no `MEMORY.md` index lines,
so whether a fork inherits an index its parent has Read is unprobed.

---

**D92 — A recall decides from the index copy in context, and Reads the index
once where no whole copy is**

Whether the index is in context before any Read depends on the harness and on a
switch gitlore does not set.

- **Claude Code, by default,** preloads the root `MEMORY.md` as a
  `Contents of <store>/MEMORY.md` block. Observed on 2.1.333 in the main
  session, in a `general-purpose` subagent, and on a resume after a compaction.
  The copy is cut at 200 lines, then at the last newline within 25,000
  characters (UTF-16 code units, not bytes), and a cut copy ends with a
  `> WARNING: MEMORY.md is …` line saying only part of it was loaded.
- **Claude Code with `CLAUDE_MEMORY_STORES` non-empty,** or the server-side flag
  `tengu_moth_copse` true, preloads no index, in the main session or a subagent.
  It runs its own retrieval in the main session instead, which chooses by
  filename and frontmatter `description:` and never reads the index
  ([cc-memory-retrieval.md](cc-memory-retrieval.md)). The flag's value on other
  accounts is unknown.
- **Mistral Vibe** preloads no index and has no session-start event, and a Vibe
  subagent gets no D87 line (D93).

A Read of the index meets neither preload cap: a 180-line, 26.4 KB index arrived
whole. Evidence, runs and binary quotes: `plans/2026-12-01-index-cap-probe.md`.
Not probed: an interactive session, a compaction inside one process, a fork, and
agent types other than `general-purpose`.

The skill body therefore keys on what the agent can see, not on the harness or
the switch. A recall decides from the whole index where the context holds it,
preloaded or Read earlier; where it holds none, or a copy cut by the cap, the
recall Reads `<mempath>/MEMORY.md` once and later recalls decide from that copy.
So a session that crosses three moments pays for at most one Read. A compaction
that discards the copy leaves none in context, and the same test covers it; an
index changed since the copy was loaded, by an edit or by a command that
rewrites it, is read again, once per change. A Read before every recall
(rejected below) charges every selection a round trip against a once-per-session
event, and D74's writers compose the index precisely when they change it.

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

**The whole index injected into every subagent.** The index is the largest file
a recall reads, and most subagents never recall: injecting it charges every
dispatch for a lookup few make, and the injected copy sits in the context of
every agent a fan-out starts. One line naming the store and the file costs the
few tokens of the line, and an agent that needs a recall reads the index once
(D87). Where Claude Code preloads the index into a subagent by itself, a second
copy would only repeat it.

**A Read of the index before every recall.** The inverted D92: re-reading guards
against an index that changed since the last look, but the index's writers
compose it at the change (D74), so the hazard is a mid-session rewrite and a
stale trigger costs a skipped paragraph, not a wrong action. The cost is a round
trip on every recall.

**Recall triggered by a token in a tool result.** The agent notices, mid-task, a
string the index has a line for — an error, a flag, a symptom — and recalls
then. Judging that needs the index in context while the token passes, which not
every session has: Claude Code with `CLAUDE_MEMORY_STORES` set and Mistral Vibe
preload none (D92), and reading the index to check each tool result would charge
every call for it. The moments the agent crosses in its own work need no such
judgement: each is crossed whatever the context holds, and a recall there reads
the index if it has to (D18).
