Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate is not below the follow-up plan's 17% to 20% baseline, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Release `dev` onto `main` through `edify:release`: since 0.17.0 it carries the auto-mode no-remote fix (b356dcf2, 4146ba8c), the decisions index split, D98, the leftover-module-dir refusal (1bf97213), the CLAUDE_CONFIG_DIR lookup (79af2d10, 34b26681), the memory-redirect node split (fd0cf41d) the own --settings pass-through (6463a24e, 53b9654e), the foreign memory pin refusal (571f843c, 0fbb537d, db3521e3) and the upgrade notice's CLAUDE_CONFIG_DIR record lookup. Trigger: my human partner asks for it (put on hold 2026-12-05).

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

- Pre-push pin check never runs when the hook's stdin arrives empty: lefthook's wiring lacks `use_stdin: true` (unprobed; documented default), and a direct-wired hook body that reads stdin before the appended gitlore line drains it (probed). Actionable now: probe lefthook and overcommit, then fix the wiring in scripts/hook-manager/. Evidence: A1/O4 in plans/2026-12-07-release-review/.

- Pre-push skips the pin check when this checkout's `.gitmodules` yields no memory path: a malformed working-tree `.gitmodules` (A4, also skips the memory publish) or a checked-out branch without the gitlore-memory entry while the module store exists (O5). Actionable now: run the pin check against the module store when it exists. Evidence: plans/2026-12-07-release-review/.

- Bare `fetch origin live` reads of `origin/live` miss on a memory or tier origin with no fetch refspec (left by `git submodule sync` before c8e56bcf): scripts/resolve.sh:222, scripts/lib/session-memory.sh:114, util-merge-state.sh:158, resolve-unresolvable.sh:168 and :187, session-tiers.sh:77; tier pushes in resolve-push.sh do not update the tier's `origin/live` after, so push-memory.sh's before/after comparison reports such a tier unpublished and the post-loop pass pushes it again. Actionable now: give each the explicit `+refs/heads/live:refs/remotes/origin/live` destination, as resolve-push.sh's memory fetch has. Evidence: plans/2026-12-07-release-review/triage.md.
