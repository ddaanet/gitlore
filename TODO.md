Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate is not below the follow-up plan's 17% to 20% baseline, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Release `dev` onto `main` through `edify:release`: since 0.17.0 it carries the auto-mode no-remote fix (b356dcf2, 4146ba8c), the decisions index split, D98, the leftover-module-dir refusal (1bf97213), the CLAUDE_CONFIG_DIR lookup (79af2d10, 34b26681), the memory-redirect node split (fd0cf41d) and the own --settings pass-through (6463a24e, 53b9654e). Trigger: my human partner asks for it (put on hold 2026-12-05).

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.



- Pre-push refusal of a foreign memory pin or url, on any pushed branch: decide the plan's open url-move override, then implement. Plan: plans/2026-12-05-pre-push-foreign-pin.md.

- `scripts/cc-hooks/plugin-upgrade-batch.sh:40` defaults to `$HOME/.claude/plugins/installed_plugins.json`, ignoring `CLAUDE_CONFIG_DIR`, the bug `gitlore_cc_memory_dir` had. Read in the code, not run. Actionable now: reproduce it in a bats fixture, then read the variable.
