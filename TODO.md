Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate is not below the follow-up plan's 17% to 20% baseline, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

- On hold by my human partner since 2026-12-04, until they lift it: after the release carrying the launcher fixes, update the launcher copies in the sibling repos from a gitlore session: every repo under `~/code` whose tracked `.gitlore/bin/claude` differs from `scripts/install/launcher-shim`, 23 on 2026-12-04, autodrive-handoff (`handoff`) first because its `just precommit` runs `claude plugin test`. Copy the released shim and commit that file alone in each. `devddaanet` and `dvf-map` were busy on 2026-12-04: ask before touching them. Also the global copy at `~/.gitlore/bin/claude`. Record: plans/2026-11-28-launcher-breaks-plugin-test.md.

- Release `dev` through `edify:release` (the `claude remote-control` fix is reviewed): it carries that fix, the launcher's verb passthrough and the sentinel in the injected settings.
