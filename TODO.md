Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.

- Release the dev commits since 0.19.0 through edify:release; trigger: now, my human partner asked for it. The race fix, its review fix and the push-message fix are content commits that had only per-commit medium reviews, so start at step 2 over main...dev.

- `tests/install_remote.bats` "auto mode with no gh leaves a local-only install" failed once in a full run on 2026-12-13, passed alone and in later gates; cause unknown. Actionable on its next failure.

- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox).

- `gitlore-push` publishes a memory HEAD whose tier pin no tier remote holds: with another worktree's memory commit on `live` recording a tier commit only that worktree's tier clone has, `checkout --detach live` here and a push send that commit to memory's remote (exit 0, only the dirty-tier `NOT published` line). D79 (unresolvable pin) is not enforced on the push path. /gitlore:merge's D59 adoption of a `live` ahead of HEAD makes the same move (unprobed). Reproduce from the fixture of the last test in `tests/push_live_race.bats`, then push again after the checkout. Design fork (a guard enforcing D79 on the push path): actionable on the next design pass, or on a report of a memory remote holding a pin no tier remote has.

- A refused memory push in the worktree race exits 0 with HEAD moved onto another worktree's unpublished commit: `scripts/lib/resolve-push.sh` `behind` arm calls `gitlore_merge_one_store`, whose root catch-up runs `checkout --detach live` after `live` moved past the sent `$memhead` (found by the 0.20.0 release review; the second test in `tests/push_live_race.bats` passes through it asserting only status 0). Same D79 fork as the unguarded-pin entry above: fix with it; actionable on that design pass.
