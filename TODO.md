## Remaining

Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.

- Port gitlore to Mistral Vibe: iteration 1 (skills-only) landed on `dev` in `1bae97b7..82e080..`; iteration 2 (hooks, D93) landed 2026-11-25 on `dev` in `2f0a8158..95253dd7` — `scripts/vibe-hooks/subagent-store-line.sh` wired as a foreign `pre_tool` hook, `install.sh --user`, plugin-manifest hooks probed inert (no execution adapter in 3.0.1), same-named user hooks probed winning and missing hook commands probed fail-open. Left: the release carries the wired hook — until a `just release` cuts the snapshot and `install.sh --tag` re-pins the machine install, the user-wide hook's command points at a script the `v0.14.0` snapshot lacks (fail-open, probed 2026-11-25: a nonexistent command leaves the session clean). Records: plans/2026-11-25-vibe-port.md, plans/2026-11-25-vibe-hooks.md.

- Route `inbox/brief-launcher-shim-ls-tree.md`: an unstarted task's input — its work is not scheduled. The vibe-install brief moved to plans/2026-11-24-brief-vibe-install.md and rides the install commit.

- Pre-existing unit-suite failures on clean `bc9e3d11`, found 2026-11-25 running `just test-unit` for the Vibe port: 15 tests red on a fresh clone of HEAD before any port change — the `commit_pin_guard_yield*`/`commit_memory_landing` yaml-red suites (`assert_yielded`/`assert_a_yielded` named in the failing block) and two `install_remote.bats` refusals whose output unexpectedly contains `/gitlore:resolve`. Baseline evidence and full log names are in plans/2026-11-25-vibe-port.md. Same-name failures with and without the port working tree; needs a session to debug the guard suites or the environment drift since the 2026-11-24 gate.


- `AGENTS.md` at the repo root is a new file for the handoff plugin install — a loader line telling a fresh session to read TASK.md, TODO.md, CLAUDE.md, memory/MEMORY.md and memory/ddaanet/shared-claude.md before its first reply (pattern from the autodrive-handoff README's install section).

- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Release `dev` through `edify:release`: it carries the D87 `SubagentStart` hook, which reaches no user before a release. Started 2026-11-24 (step 2, `/simplify`, dispatched). Step 3's Fable code review is held until Wednesday 2026-11-25 by my human partner (Fable quota spent); the Codex, skill-reviewer and plugin-validator reviews ran on 2026-11-24 over `b336709d` (Codex: one high, the bookkeeping commit's snapshot race in `scripts/lib/resolve-commit-takes.sh`), their reports in plans/2026-11-24-release-reviews.md; triage waits for the Fable review.


- Subagent recall (D87, the `SubagentStart` hook) is done and reaches no user before a release (see the release entry). Left: whether a fork sees the parent's `MEMORY.md` is unsettled, and a hook registered by a plugin rather than project settings is unprobed. Until a release carries the hook, a dispatch brief that wants recall in a subagent carries the store line and says to Read `<store>/MEMORY.md` first. Steps and probes: plans/2026-11-23-subagent-recall.md.
- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) was applied on 2026-11-19. Left: on or after 2026-12-01 (about 40 more reviews at October–November's 3.5 to 3.7 a day), recount on the report's filters (labels present before the summary, challenges per review); if the rate has not moved, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; applied text, evals and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.
