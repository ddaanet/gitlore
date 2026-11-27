# The Vibe route for the memory-merger dispatch

Mistral Vibe has no `Task` tool and loads no `gitlore:memory-merger` profile, so the
two turns of the merge run through a child spawned by name from the `agents`
namespace (D96). Read this when the loaded skill's text ends with a base
directory line.

## Turn 1 — spawn and wait

The plugin root is two levels up from the skill's base directory: the profile is
at `<base>/../../agents/memory-merger.md`. Resolve it to an absolute path, then
spawn inside a `run_typescript` program:

```ts
await tools.agents.spawn({name: "memory-merger", message: "<message>"});
```

The message tells the child to read `<plugin root>/agents/memory-merger.md` and
follow it as its instructions, and carries the state-file path, the continuation
command verbatim and any problem lines the directive carried. `spawn` returns
`{"type":"success"}` without waiting: call the `wait` tool until it reports
`Subagent memory-merger completed turn 1.`, then read the child's summary.

## Turn 2 — resume

Review the summary as the skill prescribes, then resume the same child, its
context kept, in a `run_typescript` program:

```ts
await tools.agents.send_message({agent_path: "memory-merger", message: "approved"});
```

The message is `approved` or `rejected: <specific reason>`, as in the skill.
Wait for `Subagent memory-merger completed turn N.` with the next N, and read the
child's report. A re-synthesis after a rejection, or after the continuation's
refusal, is another `send_message` to the same `agent_path`.
