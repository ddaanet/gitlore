---
name: recall
description: Fetch specific memory bodies into context on demand. Use when a tool result or a file surfaces a token the memory index has a line for — an error string, a flag, a git message, a symptom. Also use at a checkpoint another skill prescribes (after reading a task input, after exploring the code and before writing anything durable), and when the user asks to "recall", "check memory", or "what do we know about X". Not needed for facts already in this context.
---

# Active recall

## 1. Decide from the index

The index `<mempath>/MEMORY.md` reaches your context once per session: loaded
at session start where the harness does that, or by the first recall that
needs it. Decide from the copy in your context, so one session's recalls read
it once. If it is not in your context yet, Read it now. If it is, do not Read
it, do not grep it, do not run anything. Read it again — once, not per recall —
when a compaction has happened since you read it, or it was edited this
session.

In a subagent the line `gitlore: the memory store is at …` in your context says
the index was not loaded there: the first recall Reads it. A subagent whose
context carries no such line skips the recall rather
than deriving the path, carries on with its task, and says in its report that
the line was missing.

Each line is a routing entry — a title, a path, and the trigger keywords. You
decide from the line; the fact itself lives only in the file.

## 2. Match the installed skills too

The installed skills' descriptions are in your context too, and are a second
routing table: decide from them the same way, with no tool call. Match
the task against them as well as the index, and load a skill whose description
names the moment at hand and whose body is not already in this context. A
skill body costs more than a memory file, so load only a skill naming this
moment, not every adjacent one. A loaded skill does not count toward the five
bodies below.

## 3. Select at most five

- Pick only entries you are **certain** will help with what you are doing right
  now, judged from the title and the hook text.
- **Unsure means no.** Be selective and discerning. Five is a ceiling, not a
  target — two precise entries beat five plausible ones.
- **Pick a trigger you have actually seen** — in a tool result, in a file, in the
  user's words — not an entry that merely sounds related to the topic.
- **Match on what the task is about, not on keyword overlap.** A project-state
  line describes an ongoing focus, not what every task is about: an entry
  mentioning "performance" is not relevant to a task that merely contains the
  word.
- **Do not re-select** a body already in this context, or one you pulled earlier
  in this conversation.
- **An empty selection is a real answer**, and a cheap one. Say so in a clause
  and carry on — the checkpoint exists to force a decision, not to manufacture a
  lookup.

## 4. Read them in one batch

Issue every Read, and the Skill call for any skill from §2, in a **single
message**, so the whole selection costs one round trip. A path in the index is
store-relative, so prefix it with `<mempath>/`: `- [T](ddaanet/foo.md)` is at
`<mempath>/ddaanet/foo.md`. `<mempath>` is the path the line `gitlore: the
memory store is at …` in your context names — absolute in a session-start
report, relative to the repository root in a dispatch brief or a project
`AGENTS.md`, where the session's working directory is the repository root. It
costs no tool call and the Reads take it as is.

Then act on what you read.
