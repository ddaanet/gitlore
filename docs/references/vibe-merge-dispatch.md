# Mistral Vibe merge dispatch — decision D96

How the resolve skill's memory-merger runs under Mistral Vibe. Read this node
while changing `skills/resolve/references/vibe-dispatch.md` or
`agents/memory-merger.md`; the platform context is in
[vibe-platform.md](vibe-platform.md).

- The merge dispatch — **D96** the merge runs as a child spawned by name with
  `agents.spawn` and resumed with `agents.send_message`

*Rejected:* the main agent merging inline under Vibe · a Vibe agent profile for
the memory-merger.

---

**D96 — The merge dispatch runs as a spawned child**

The resolve skill dispatches `gitlore:memory-merger` through `Task` under Claude
Code. Vibe has no `Task` tool and loads no plugin agent profile, so the skill's
Vibe route (`skills/resolve/references/vibe-dispatch.md`) spawns a child inside
a `run_typescript` program,
`tools.agents.spawn({name: "memory-merger", message})`. The message tells it to
read `agents/memory-merger.md` under the plugin root (two levels above the
skill's base directory) and carries the state-file path, the continuation
command verbatim and the problem lines. `spawn` returns without waiting; the
parent waits with the `wait` tool for "Subagent memory-merger completed turn
N.", reviews the summary as the skill prescribes, and answers with
`tools.agents.send_message({agent_path: "memory-merger", message})` — a new turn
in the same child session with its context kept (probed on Vibe 3.0.1,
2026-11-27: a token given at spawn was written by the child in its second turn,
from a message without it). The two-turn approval gate of the agent file is
unchanged. The skill body stays harness-neutral, with an entry clause naming
both mechanisms (D90); the profile names the tools of both harnesses.

**The main agent merging inline under Vibe.** It loses the independent review:
the agent that synthesized would approve its own synthesis, and D49's reasoning
— review by a party that did not write it — has no subject.

**A Vibe agent profile for the memory-merger.** A second profile kept in step
with `agents/memory-merger.md` by hand drifts, and the profile file read by a
named child carries the same instructions in one file.
