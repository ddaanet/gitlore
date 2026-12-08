Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate is not below the follow-up plan's 17% to 20% baseline, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

- Husky wiring appends the gitlore exec line after a `.husky/pre-push` body that already contains `exec` (e.g. `exec npm test`), where it never runs; `wire-direct.sh` refuses that case (D25), `wire-husky.sh` does not. Actionable now: give husky the same refusal. Found in the review of f73b9676.

- The `test-unit` gate's cache misses a new top-level tracked file: its inputs hash named paths only, so `tests/justfile_gate_inputs.bats` (every top-level entry is a gate input or an exclusion) stays cached and green when a root file is added (d6bb18cf passed precommit, then failed that test). Actionable now: make the set of top-level tracked entries part of the hashed inputs of the gate running that suite.

- Pre-push skips the pin check when this checkout's `.gitmodules` yields no memory path: a malformed working-tree `.gitmodules` (A4, also skips the memory publish) or a checked-out branch without the gitlore-memory entry while the module store exists (O5). Actionable now: run the pin check against the module store when it exists. Evidence: plans/2026-12-07-release-review/.

- Bare `fetch origin live` reads of `origin/live` miss on a memory or tier origin with no fetch refspec (left by `git submodule sync` before c8e56bcf): scripts/resolve.sh:222, scripts/lib/session-memory.sh:114, util-merge-state.sh:158, resolve-unresolvable.sh:168 and :187, session-tiers.sh:77; tier pushes in resolve-push.sh do not update the tier's `origin/live` after, so push-memory.sh's before/after comparison reports such a tier unpublished and the post-loop pass pushes it again. Actionable now: give each the explicit `+refs/heads/live:refs/remotes/origin/live` destination, as resolve-push.sh's memory fetch has. Evidence: plans/2026-12-07-release-review/triage.md.
