# Note: the AGENTS.md managed block reads as cruft in a consumer

From a session in `ddaanet/autodrive-handoff`, 2026-11-28, after running
`scripts/vibe/install.sh` (dist-v0.15.0) there.

## What happens

The install appends this block to the end of a consumer's tracked `AGENTS.md`:

```text
<!-- gitlore: managed -->
gitlore: the memory store is at memory — skills and commands that open it or run a command on it use this path; resolve it against the repository root.
```

My human partner, seeing it in the committed `AGENTS.md`, asked "why the cruft
at the bottom of the AGENTS.md?". The block is hand-unfixable in the consumer: a
re-run strips the marker and the store line wherever they sit and re-appends
them (`install.sh`, the D85 block).

## Why it reads as cruft

- An HTML comment marker in a file whose other content is prose addressed to the
  agent. Vibe splices `AGENTS.md` verbatim, so the marker also reaches the
  model.
- The store line carries the Claude Code session-start phrasing ("skills and
  commands that open it or run a command on it use this path"). Inside a
  hand-written `AGENTS.md` it repeats what the surrounding text often already
  says: autodrive-handoff's `AGENTS.md` already tells Vibe to read
  `memory/MEMORY.md`.
- It sits detached at the end, with no heading or sentence tying it to the rest
  of the file.

## What stays

The line's literal prefix `gitlore: the memory store is at ` is what
`gitlore:memory-writing` Q2 and `gitlore:commit` step 3 key on, and the relative
path is right for a tracked file. Neither is in question.

## Directions to weigh (input, not a decision)

1. Drop the separate marker line and identify the block by the store line's own
   prefix, which the awk already matches.
2. Shorten the store line for the AGENTS.md form to what an AGENTS.md reader
   needs: the prefix, the path, and "relative to the repository root".
3. Give the block a one-line heading or lead-in so it reads as part of the file.
