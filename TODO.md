- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox); the entry also emits the `gitlore-pre-push` wrapper, which retires the README's by-hand `emit-wrappers.sh` step, since the Vibe install runs outside any repo.

- Guard D79 (unresolvable pin) on the push path: `gitlore-push` and a refused push in the worktree race can publish or move onto a memory HEAD whose tier pin no tier remote holds, exiting 0. Design fork, adds surface. Plan: `plans/2026-12-17-d79-push-path-guard.md`. Trigger: the next design pass, or a report of a memory remote holding a pin no tier remote has.

- Cross-repo parent merge for an outside contributor's PR carrying a memory pin or module URL. Plan: `plans/2026-12-17-cross-repo-parent-merge.md`. Trigger: the first such PR.

- Move agent-facing scripts' `gitlore:` lines from stderr to stdout, one sweep with its 119 `--separate-stderr` test files. Plan: `plans/2026-12-17-output-channels.md`. Trigger: a harness or channel seen dropping stderr from an agent's report.
