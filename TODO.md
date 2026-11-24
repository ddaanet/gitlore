## Remaining

Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.

- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Release `dev` through `edify:release`: it carries the D87 `SubagentStart` hook, which reaches no user before a release.


- Subagent recall (D87, the `SubagentStart` hook) is done and reaches no user before a release (see the release entry). Left: whether a fork sees the parent's `MEMORY.md` is unsettled, and a hook registered by a plugin rather than project settings is unprobed. Until a release carries the hook, a dispatch brief that wants recall in a subagent carries the store line and says to Read `<store>/MEMORY.md` first. Steps and probes: plans/2026-11-23-subagent-recall.md.
- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) was applied on 2026-11-19. Left: on or after 2026-12-01 (about 40 more reviews at October–November's 3.5 to 3.7 a day), recount on the report's filters (labels present before the summary, challenges per review); if the rate has not moved, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; applied text, evals and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.
- Parked by my human partner on 2026-11-19: whether the per-commit `/code-review medium` runs asynchronously, so it no longer blocks the next slice. The session-log evidence is gathered (2026-11-24): it recommends against a blanket switch and for a narrow form (background review only when the next slice's files are disjoint, fix-commit reviews and red reviews stay blocking). Left: my human partner's call. Report: plans/2026-11-24-report-async-commit-review.md; detail: plans/2026-11-23-async-commit-review.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.
- Sandbox masks in memory commits (D89, plan plans/2026-11-05-sandbox-masks-committed-to-memory.md): a re-run of install over an already registered store writes no exclude block until the next session start.
