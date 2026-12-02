Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) was applied on 2026-11-19. Left: on or after 2026-12-01 (about 40 more reviews at October–November's 3.5 to 3.7 a day), recount on the report's filters (labels present before the summary, challenges per review); if the rate has not moved, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; applied text, evals and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

- Make the launcher shim stop breaking `claude plugin test`: it puts `--settings` before the subcommand, which `plugin test` refuses with exit 1 (reported on claude 2.1.332), so a gate that runs it fails from a terminal. Reproduce it, then choose the direction with my human partner. After the memory-worthiness recount. Brief: plans/2026-11-28-launcher-breaks-plugin-test.md.

- Decide whether to add an MIT LICENSE file, and under which copyright name: the plugin validator reported on 2026-12-02 that both manifests declare MIT and the repository root has no LICENSE (not checked since); `dist.include` would need to list it. Trigger: my human partner's answer.

- Release `dev` through `edify:release`: it carries the index size notices' 200-line warning. Trigger: the edit-time notice wording has landed and been reviewed, and my human partner says to start.
