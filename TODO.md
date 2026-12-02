Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate has not moved from 22.5%, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

- Make the launcher shim stop breaking `claude plugin test`: it puts `--settings` before the subcommand, which `plugin test` refuses with exit 1 (reported on claude 2.1.332), so a gate that runs it fails from a terminal. Reproduce it, then choose the direction with my human partner. Brief: plans/2026-11-28-launcher-breaks-plugin-test.md.

- `claude remote-control` (`rc`) exits 1 through the launcher shim ("`--settings` before `remote-control` is not carried over", claude 2.1.334, 2026-12-02). It starts sessions, so a passthrough would run them without the memory redirect; its own `--settings <file>` goes after the verb. Choose the direction with my human partner, after the `claude plugin test` fix.

- Decide whether to add an MIT LICENSE file, and under which copyright name: the plugin validator reported on 2026-12-02 that both manifests declare MIT and the repository root has no LICENSE (not checked since); `dist.include` would need to list it. Trigger: my human partner's answer.

