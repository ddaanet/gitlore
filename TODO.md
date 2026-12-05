Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate is not below the follow-up plan's 17% to 20% baseline, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Release `dev` onto `main` through `edify:release`: since 0.17.0 it carries the fix that install's auto mode creates no memory remote for a parent without an origin (b356dcf2, with its test fix 4146ba8c), plus the decisions index split and D98. Actionable now.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.


- Decide the launcher's handling of a user's own `--settings`: Claude Code 2.1.337 keeps only the last `--settings` flag, so `claude --settings mine.json` drops the redirect (scripts/install/launcher-shim:154) while line 156 still exports `GITLORE_LAUNCHED`, and SessionStart does not warn. Options: pass through unredirected and unlaunched as Remote Control does (line 48), or merge the user's settings into one flag. Actionable now: awaiting my human partner's call.

- `scripts/cc-hooks/plugin-upgrade-batch.sh:40` defaults to `$HOME/.claude/plugins/installed_plugins.json`, ignoring `CLAUDE_CONFIG_DIR`, the bug `gitlore_cc_memory_dir` had. Read in the code, not run. Actionable now: reproduce it in a bats fixture, then read the variable.
