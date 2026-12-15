The 2026-12-15 design pass's decisions and their evidence are in `plans/2026-11-23-design-questions.md`.


- `tests/install_remote.bats` "auto mode with no gh leaves a local-only install" failed once in a full run on 2026-12-13, passed alone and in later gates; cause unknown. Actionable on its next failure.

- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox); the entry also emits the `gitlore-pre-push` wrapper, which retires the README's by-hand `emit-wrappers.sh` step, since the Vibe install runs outside any repo.

- `gitlore-push` publishes a memory HEAD whose tier pin no tier remote holds: with another worktree's memory commit on `live` recording a tier commit only that worktree's tier clone has, `checkout --detach live` here and a push send that commit to memory's remote (exit 0, only the dirty-tier `NOT published` line). D79 (unresolvable pin) is not enforced on the push path. /gitlore:merge's D59 adoption of a `live` ahead of HEAD makes the same move (unprobed). Reproduce from the fixture of the last test in `tests/push_live_race.bats`, then push again after the checkout. Design fork (a guard enforcing D79 on the push path): actionable on the next design pass, or on a report of a memory remote holding a pin no tier remote has.

- A refused memory push in the worktree race exits 0 with HEAD moved onto another worktree's unpublished commit: `scripts/lib/resolve-push.sh` `behind` arm calls `gitlore_merge_one_store`, whose root catch-up runs `checkout --detach live` after `live` moved past the sent `$memhead` (found by the 0.20.0 release review; the second test in `tests/push_live_race.bats` passes through it asserting only status 0). Same D79 fork as the unguarded-pin entry above: fix with it; actionable on that design pass.

- Stage the moved tier when a tier's fetch failed: in `gitlore_merge_stores` (`scripts/lib/resolve-merge-stores.sh`), the unresolvable-gitlink refusal after a carried rc 2 runs the compose staging only, never committing, when root is known behind `origin/live`, so memory commits stop being refused while another tier's remote is down. Pin it in `tests/merge_memory_tiers.bats` from "Unrecorded tier after a failed fetch" in the plan `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass.

- Move `resolve.sh`'s `ls-remote origin` probe after `gitlore_guard_stale_merge_state` and `gitlore_resolve_check_pins`, so an unreachable memory remote no longer masks them; a bats case per masked report. Section "Resolve order: local gates before remote gates" in `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass.

- Run every store's local gate before any remote gate in the default resolve run (two-pass store loop), so an earlier tier's failed fetch cannot end the run before a later store's local divergence is prepared. Section "Resolve order: local gates before remote gates" in `plans/2026-11-23-design-questions.md`. Trigger: a report of an unreachable remote masking a later store's local divergence.

- Name the hand abort of a prepared tier merge: the tier's SessionStart notice (`scripts/lib/session-memory.sh`) and the resolve skill's "Abandoning a prepared merge" section name `git -C <tier> merge --abort` and say the merge is prepared again while the divergence stands. Probe result in "Abort for a prepared tier merge" in `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass.

- Split `scripts/add-tier.sh:91` by the merge state file: a merge gitlore prepared keeps `/gitlore:resolve`; a hand-run merge (`MERGE_HEAD`, no state file) gets session start's wording from `session-memory.sh:203-210` (look, `git merge --abort` only on confirmation), with a bats case per arm. Section "Hand-run merge refused by `gitlore-add-tier`" in `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass.

- Check a new tier's carrier before `gitlore-add-tier` writes to root: `git clone` the tier to `$mempath/$name`, run the carrier check, remove the clone and exit non-zero on a problem, else let `submodule add --name` adopt it. Probe the adoption first, with the `.gitmodules` URL rewrite at `add-tier.sh:224`; the fallback is a scratch clone. Section "Problems in a new tier's own index" in `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass.

- Report a stale launcher shim at session start: a per-repo `.gitlore/bin/claude` or the global shim that differs from `scripts/install/launcher-shim` gets a verbatim copy command, never a rewrite; the shim's own failure message names the repair. Check the other installed shims first, read-only. Section "Installed launcher shims are never refreshed" in `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass.

- Re-authored recorded tier commit: re-probe `move_tier_diverged_off_pin` for the real `/gitlore:merge` and checkout-remedy output, then make the remedy first name `git -C <tier> branch <name> HEAD` to keep the re-authored commit reachable. `/gitlore:merge` stays unchanged. Section "Re-authored recorded tier commit" in `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass; if the merge loops rather than stalls, it returns as a design question.

- Reword the D79 text and the `revert-pin` dirty-memory message (`scripts/lib/resolve-unresolvable.sh:223`, "a memory commit is refused over the lost pin") to say the commit yields where the take would refuse for uncommitted changes (D50). Section "After the pin guard yield" in `plans/2026-11-23-design-questions.md`. Trigger: now, decided in the design pass.

- Fold `docs/decisions.md` into the hub (`docs/design.md`): design.md plus decisions.md are 38162 bytes against the 20000 cap, so a bullet audit moves 18162+ bytes of argument to reference nodes and two tools are retargeted. Plan `plans/2026-10-31-hub-keeps-conclusions.md`. Trigger: now, my human partner wants it done as soon as possible.

- Cross-repo parent merge for an outside contributor's PR: pin-only and pin-plus-URL cases, a foreign module URL landing on `main`, and a tier pin held only on a non-`live` remote branch (reads as unresolvable; SessionStart and resolve fetch `origin live` only). Probe evidence in "Cross-repo parent-merge story" in `plans/2026-11-23-design-questions.md`. Trigger: the first PR from an outside contributor carrying a memory pin or module URL.

- Agent-facing scripts (`resolve.sh`, the continuation, the takes) put every `gitlore:` line on stderr; the rule is all-stdout for a script with no pipeable data stream (brief `plugin-craft/inbox/2026-11-07-brief-agent-output-channels.md`). A sweep of 113 `--separate-stderr` test files, decided as one design change. Trigger: a harness or channel seen dropping stderr from an agent's report (Vibe is the likely first).

- Tier moves a take or resolve leaves unrecorded, and a push with one unreachable tier that exits 2 before `gitlore_push_stores` records the tiers taken earlier: three detours, each cured by one `/gitlore:merge`. Rule "every exit records the tiers it moved" manufactures a divergence on a clean root behind `origin/live`. Sections "Tier moves a take or resolve leaves unrecorded" and "A push with one unreachable tier" in `plans/2026-11-23-design-questions.md`. Trigger: a session reports a refused memory commit, or a "state is healthy" line, that one `/gitlore:merge` then changes; re-probe from a fixture first.

- Cleanup, its own commit: one `gitlore_fetch_live` for the four "fetch origin live; a missing remote ref means empty" copies (`session-memory.sh`, `session-tiers.sh`, `resolve-merge-stores.sh`, `resolve-take-tiers.sh`), which have drifted on fetch flags and drop git's progress lines from one session warning. Section "Cleanups deferred by the 2026-11-10 `/simplify`" in `plans/2026-11-23-design-questions.md`. Trigger: the lost-gitlink and failed-fetch fixes above have landed, since they edit the same files.

- Cleanup, its own commit: one `gitlore_tier_pin_relation` on `gitlore_ref_relation` for the five functions that place a tier's HEAD against its pin (`gitlore_compose_check_pins`, `gitlore_tiers_ahead_of_pin`, `gitlore_tiers_off_pin`, `gitlore_tier_pin_absent`, `gitlore_repair_moved_carrier`). Plan section "Cleanups deferred by the 2026-11-10 `/simplify`". Trigger: the lost-gitlink and failed-fetch fixes above have landed.

- Cleanup, its own commit: `gitlore-commit` runs `gitlore_compose_pending` twice (`commit-memory.sh`, `resolve-sync-memory.sh`) with nothing written between, and the pin check three times. Plan section "Cleanups deferred by the 2026-11-10 `/simplify`". Trigger: the lost-gitlink and failed-fetch fixes above have landed.

- Cleanup, its own commit: a push fetches each tier's `origin live` two or three times and has two dirty-tier gates (`gitlore_refuse_dirty_tiers` pre-empts the tier arm in `gitlore_merge_one_store`). Plan section "Cleanups deferred by the 2026-11-10 `/simplify`". Trigger: the lost-gitlink and failed-fetch fixes above have landed.

- Cleanup, its own commit: `gitlore_compose`'s bounded three-pass loop works around a pass that is not a fixed point (adoption ordered after the down projection); order the passes so one suffices. Plan section "Cleanups deferred by the 2026-11-10 `/simplify`". Trigger: the lost-gitlink and failed-fetch fixes above have landed.

- Cleanup, its own commit: `scripts/cc-hooks/index-sync-pre.sh` finds carriers by the glob `"$mempath"/*/MEMORY.md` while stamp keys come from `gitlore_active_tiers`, two definitions that differ for a nested tier path; use one. Plan section "Cleanups deferred by the 2026-11-10 `/simplify`". Trigger: the lost-gitlink and failed-fetch fixes above have landed.

- Cleanup, its own commit: 16 calls pass one message as both arguments of `gitlore_say_for_agent_or_user`. Plan section "Cleanups deferred by the 2026-11-10 `/simplify`". Trigger: the lost-gitlink and failed-fetch fixes above have landed.

- Cleanup, its own commit: the scratch-clone test fixture is copied about ten times across helpers and suites; one helper. Plan section "Cleanups deferred by the 2026-11-10 `/simplify`". Trigger: the lost-gitlink and failed-fetch fixes above have landed.
