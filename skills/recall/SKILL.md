---
name: recall
description: Fetch specific memory bodies into context on demand. Use before starting a new task, writing a plan, implementing, writing tests, reviewing or dispatching, and when the user asks to "recall", "check memory", or "what do we know about X". Not needed for facts already in this context.
---

# Active recall

## 1. Decide from the index

Look for the index `<mempath>/MEMORY.md` in your context: some sessions start
with it loaded, as a `Contents of …/MEMORY.md` block, and others do not.

- **The whole index is there**, loaded at the start or from your own earlier
  Read, and the file has not changed since: decide from it. Do not Read it again, do not grep it, do not run
  anything.
- **It is not there**, or the loaded copy carries a `> WARNING: MEMORY.md is …`
  line saying only part of it was loaded: Read it once. Every later recall
  decides from that copy.
- **The file changed after the copy you hold**, by your edit or by a command
  that rewrites it, such as a memory merge or a tier mount: Read it again, once
  per change, not per recall.

In a subagent the line `gitlore: the memory store is at …` in your context
names the store and its index. A subagent whose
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
- **Match against what is in front of you** — the task at hand, and what the
  session has shown in tool results, in files, in the user's words — not an
  entry that merely sounds related to the topic.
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
