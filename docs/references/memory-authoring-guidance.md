# Memory authoring guidance — decisions D47, D48, D69

Where the guidance for writing a fact and curating the index lives and where it
is invoked: a skill that fires on the write, a command a human starts, and the
three moments that act on facts already written. A node of the tiered-memory
subsystem (FR15), whose entry point is [tiered-memory.md](tiered-memory.md). The
hook pair that syncs the index with frontmatter, the routing-key advisories
(D39) and the drift sweep (D40) are in
[index-authoring-sync.md](index-authoring-sync.md).

- The authoring guidance — **D47** authoring guidance is a skill and curation is
  a command, shipped by the plugin rather than held as memories · **D48** the
  skill is invoked by directive at the three moments that act on facts already
  written · **D69** the gate reads an owned-projects inventory, the approval
  summary answers an existence question per new fact, and the agent writes its
  verdict in the reply, three lines per fact

*Rejected:* a `PreToolUse` deny on writes under `memory/` · an index-size
trigger for the audit · carrying the index lines' routing surface into the
descriptions · listing the sibling repositories' plugins at each gate instead of
holding a list · the route alone, with no inventory · an index line for the
inventory fact · a general memory reviewer · a Trigger line of its own.

---

**D47 — Authoring guidance is a skill and curation is a command, shipped by the
plugin rather than held as memories**

The rules for what a fact says, whether it should exist, which tier it lands in
and whether its index line routes are `skills/memory-writing/SKILL.md`; the
store-wide pass — the two budgets and the preload cap, before-and-after
vocabulary counts, the two adversarial auditor briefs, the plain-word sweep and
the whole-submodule frontmatter review — is `commands/index-audit.md`. Both were
first written as memory facts in a shared tier and grew to 32 KB across two
files with the two longest index lines in the store, 1,459 B between them.

**A memory whose body reduces to "when writing a memory, do X" is owned by the
thing that fires at that moment.** That is the skill's own ownership rule
applied to itself, and gitlore is the plugin that owns the moment: it ships
`merge`, `push`, `recall` and `resolve`, and nothing owned authoring or
curation, which was a gap in the plugin's surface rather than a fact to keep.
The skill self-triggers on the write, so the moment is mechanical and
detectable; the audit is a pass a human decides to run, so it is a command. Off
the index, the seam between the two runs by moment rather than topic — the
trigger-writing half of the old curation fact fires on every memory write and
moved into the skill; budgets and levers fire only on a curation pass.

**Only a fact with a gitlore-owned moment converts.** Guide shape is not the
criterion. Facts that fire at "about to accept a green test" or "about to write
a design doc" stay memories, because gitlore owns neither moment.

**The descriptions are short.** A skill or command description is injected every
session exactly as an index line is, so carrying the line's routing surface into
the description would be a lateral move. Both triggers are computable — a write
under `memory/`, an explicit invocation — so neither description carries routing
surface; together they cost ~140 B of always-on context against the 1,459 B of
capped index they free. Evidence and provenance were cut rather than relocated:
the numbers that make a counterintuitive rule survive disagreement stay inline,
compressed to the figure, and the incidents behind them live in the tier's git
history. The one reusable artifact, the pair of auditor briefs, lives in the
command as what it dispatches with.

**No write-time hook, and no index-size trigger.** A `PreToolUse` deny on writes
under `memory/` would reach the pre-write moment at a turn's cost on every
session that writes memory, and the skill description already reaches it. An
index-size trigger fires on a condition that can be permanently true — the index
is O(N) against a fixed cap, binding near 139 facts at a disciplined 180 B per
line — so it is a livelock, and it would fire at session start before the task
has begun; D39's budget notice is the right altitude, a report a human acts on.
Whether constrained generation or unconstrained-then-review produces better
facts is left open; `just evals` can settle it. Precompact reads its directive
before it writes and handoff after, so the two placements are already split by
flow rather than held apart deliberately, and a comparison has to control for
that.

The skill ships no code, so D22's dependency argument does not reach it; D40's
drift sweep stays a manual reconcile distinct from this curation pass.

**D48 — The skill is invoked by directive at the three moments that act on facts
already written**

The skill's description reaches the moment a fact is *drafted* (D47). Three
other moments act on facts that already exist, with no write in flight for a
description to match: the **commit gate**, before the approval summary is
drafted; **`/gitlore:install`**, over a store just migrated from Claude Code's
own auto-memory; and a **tier mount**, over the local facts a newly active
tier's scope may now cover. At each of them gitlore already emits text the agent
reads, so the trigger is a sentence in that text — no new hook, and nothing
added to always-on context.

**At the gate the directive rides the approval wording in the `gitlore:commit`
skill**, so it reaches every caller that commits through the skill, including a
consumer such as `handoff` that would otherwise commit memory with no discipline
applied — the drift D19 exists to prevent. The skill is therefore two blocks:
the review directive, then the summary format. Its placement is load-bearing
rather than cosmetic: the review's edits must land *before* the summary, because
the summary describes the facts as they will be committed and an edit after it
describes a commit that no longer matches.

**Install conditions the review on an announcement, not on the store existing.**
`init-submodule.sh` prints
`gitlore: migrated auto-memory from <src> into <path>` on the branch that copies
real facts in; the scaffold branch prints nothing, because a store gitlore
itself seeded has nothing to hold against the skill. Those facts were written
under CC's generic memory instructions — no review gate, no index cap — and this
is the one moment they are all in hand. The review's edits sit uncommitted on
top of the installer's `Initial memory` commit and reach the user through FR11
when memory is next committed, which is the intended path rather than a gap:
install is git-atomic for *wiring*, and a fact change is content.

**The mount's trigger goes in the nudge, not only in the command.** The
post-mount triage nudge fires on any manifest change, including a hand edit of
`.gitlore-tiers` that never ran `/gitlore:add-tier`, so the nudge is the
mechanical surface and the command body is the one a reader of the command
finds; both name the skill. What the judgement needs is the skill's tier test
and its rule about `[[links]]` that die when a fact leaves the repo, which the
nudge names rather than restates.

**Ordering at a gate is the skill's own business**, so
`skills/memory-writing/references/gate-pass.md` (the node §9 of `SKILL.md`
points at) carries it: discard and relocate first — a fact leaving the store
needs no body or index work — then the survivors' bodies, then their index
lines. An index over the preload cap is explicitly not the gate's business;
retirement across the store stays `/gitlore:index-audit`, taken as its own
decision.

What the bats suites can hold is that each site names the skill, that the
skill's directive precedes its summary format, and that the migration
announcement fires on the migrating branch and not the scaffold branch. Whether
the agent invokes the skill on being told to is agent behaviour, and belongs to
the eval tier (NFR9).

**D69 — The memory gate reads an owned-projects inventory, and the approval
summary answers an existence question per new fact**

Measured over 243 approval rounds, 14% redirected a fact's destination and 6%
rejected a fact outright. A reviewer holding only the written rules matched most
fact-to-skill moves and none of the moves to a tool, hook or template, and
reproduced almost none of the rejections.

**What the owners list lacked was inventory.** A list of owner kinds does not
say which projects exist, that my human partner owns them, or that a fix there
beats a note. The inventory is the fact `owned-projects.md` at the root of each
mounted shared tier, read by name: `<mempath>` from the line
`gitlore: the memory store is at …` in the agent's context, the tiers from
`<mempath>/.gitlore-tiers`, a tier without the file skipped. It has no index
line, because the only moment that needs it is question 2, which the skill
fires; an index line would spend capped bytes where the index is loaded to route
to a fact one pass reads. A project the inventory does not list is asked about
at the memory gate and nowhere else, and the answer is a row added to the
inventory in the same memory change, so the question is asked once. The routing
is in the tier's `owned-projects.md`; the skill's Q2 says how to locate it.

**The rejections came from questions the skill already asks.** The incident and
the unaided-reach questions did not produce a verdict when stated as rules; they
did when applied to a named fact by a reader who doubts it. The skill's **New**
paragraph therefore states, per fact, the incident that produced it and why a
reader would not reach it unaided, beside what prompted writing it now. A caller
that invokes the skill gets the change unedited. Whether the paragraph moves the
agent's verdict is agent behaviour and untested.

**The verdict is written out, not held.** Before a fact is written, and at a
gate before its summary, the agent puts three lines in its reply per fact: the
owners it grepped, by name; the learning, which is more than its incident (the
incident stays in a body only as supporting evidence); and the forward value, as
"when \<moment\>, the next session does X where it would otherwise do Y". The
session logs of 51 checkouts up to 2026-11-19 hold 231 memory reviews, and my
human partner challenged or corrected 52 of them: 45 on worth or ownership (26
on ownership), 3 on placement, and 4 by saying the summary could not be
followed. `memory-writing` had been invoked before the proposal in 46 of the 52,
and the rate did not fall after the owner inventory landed, so the questions
were present and skipped. Lines in the reply put a skipped check in front of the
reader who approves the summary. The moment a fact fires at is a clause of the
forward-value line and not a line of its own: few challenges were about it, and
a moment with no changed act is not value. The lines stay out of the committed
summary. Whether they lower the challenge rate is agent behaviour and
unmeasured; if it does not move, the next candidate is a gate in
`gitlore-commit`, not more skill text.

## Rejected alternatives

**A `PreToolUse` deny on writes under `memory/`** to inject the authoring rules
before the fact is drafted. A hook cannot force a tool call, and an
`additionalContext` payload past ~2 KB is spilled to a file with only the head
inlined, so the body could not ride it anyway; the skill description reaches the
same moment at no per-session turn (D47).

**An index-size trigger** that invokes the audit when the index crosses the cap.
The condition can be permanently true and fires before the task begins; the D39
notice is the right altitude (D47).

**Carrying the index lines' routing surface into the descriptions.** A
description is injected every session exactly as an index line is, so the move
would free the capped index only to spend the same bytes uncapped; both triggers
are computable, so neither description needs routing surface (D47).

**Listing the sibling repositories' plugins at each gate** rather than holding a
list. The list never drifts, and costs a sweep of every sibling's plugins, hooks
and agents on every gate, for an answer that changes when a project is created
(D69).

**The route alone, with no inventory.** Naming the `inbox/` route without saying
which projects are owned leaves the agent to guess modifiability, which is the
gap the measured redirections show (D69).

**An index line for the inventory fact.** The index is capped and some stores
already exceed Claude Code's preload cap; the fact is read by name at one
moment, so a line would pay every session that holds the index for a fetch the
skill makes anyway (D69).

**A general memory reviewer.** A blind reviewer holding the written rules
reproduced few redirections and almost no rejections; a second agent with the
same rules adds a round without the inventory or the per-fact question that
carried the missing signal (D69).

**A Trigger line of its own** in the written verdict, naming the moment a fact
fires at. The forward-value line already carries the moment as its "when
\<moment\>" clause; few challenges were about the moment, and a moment with no
changed act is not value (D69).
