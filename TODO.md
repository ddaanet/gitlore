Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) was applied on 2026-11-19. Left: on or after 2026-12-01 (about 40 more reviews at October–November's 3.5 to 3.7 a day), recount on the report's filters (labels present before the summary, challenges per review); if the rate has not moved, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; applied text, evals and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

- tests/evals/lib/asserts.bats "add-tier: fails when the commit carries more than the mount" failed once under `just precommit` on 2026-11-30 and passed alone and on the gate's rerun. Its evidence line contradicts itself ("does not include '.gitlore-tiers' (committed: .gitlore-tiers .gitmodules …)"), so asserts/add-tier.sh's membership check misreads the committed list under some condition; find it. Full log: /tmp/claude-1000/plugin-dev-bats.TkxVWj.
