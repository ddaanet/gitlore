# Agent instructions

Before answering the first prompt of a session, read in the project root:
`TASK.md` and `TODO.md` (the current task frame and the only thing that
survives the /clear), then `CLAUDE.md` (whose `@`-imports load the rest),
`memory/MEMORY.md` (the memory index) and `memory/ddaanet/shared-claude.md`
(the shared tier conventions). They are binding on the session.

<!-- gitlore: managed -->
gitlore: the memory store is at memory — skills and commands that open it or run a command on it use this path; resolve it against the repository root.
