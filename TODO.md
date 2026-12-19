- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox); the entry also emits the `gitlore-pre-push` wrapper, which retires the README's by-hand `emit-wrappers.sh` step, since the Vibe install runs outside any repo.

- Guard D79 (unresolvable pin) on the push path: before `gitlore_push_live` in `gitlore_push_stores`, require every tier gitlink in `$memhead` to be an ancestor of that tier's `live` just pushed (option P2). It catches a tier clone holding the commit as a loose object that the tier remote lacks, which `gitlore_tier_holds_gitlink` accepts. Adds surface. Plan: `plans/2026-12-17-d79-push-path-guard.md`. Trigger: a recorded producer of that state.

- Cross-repo parent merge for an outside contributor's PR carrying a memory pin or module URL. Plan: `plans/2026-12-17-cross-repo-parent-merge.md`. Trigger: the first such PR.

- Printed `git -C "<path>"` commands, and the merge-continuation `cd "$repo"` line in `scripts/lib/resolve-merge-state.sh` (~203, mirrored in `skills/resolve/SKILL.md`), still put paths in double quotes, so a path holding `"`, `$` or a backtick breaks the verbatim command: `grep -rn 'git -C \\"\|git -C "%s"' scripts` finds the rest, in `add-tier.sh`, `index-compose-check.sh`, `index-compose-project.sh`, `resolve.sh`, `resolve-recovery.sh`, `resolve-recovery-repair.sh`, `resolve-merge-prepare.sh` and `resolve-adopt-report.sh`. Quote each with `printf %q` and pin it in `tests/printed_command_quoting.bats`. Trigger: actionable now.

- After the D106 fix passes `just precommit` and lands, give it the medium review loop (`drill:review`) until only lows remain. Trigger: the fix commit.

- Release `dev` to `main` with `drill:release`: it carries the lost-pin, stash, quoting and D106 fixes made since 0.20.0. Needs my human partner's go. Trigger: the D106 fix's review is clean.

- Lost-pin remedy, restore step: when memory's HEAD records the lost pin and a staged `MEMORY.md` line sits next to a line the revert removes, the printed `git stash pop --index` fails with "conflicts in index. Try without --index." and restores nothing; the changes stay in the stash. The message only says the restore can conflict. Make it say that nothing came back and what to run next (`gitlore_set_aside_lines` in `scripts/lib/resolve-unresolvable.sh`, `docs/references/unresolvable-pin.md`). Reproduced in a fixture on 2026-12-18. Trigger: actionable now.

- Staged-gitlink refusal, advice: it offers `/gitlore:commit` as one way out. From reading only: for a lost pin that only memory's remote records, that commit forks HEAD from `origin/live`, after which resolve prints no revert for it. Reproduce in a bats fixture first, then correct the advice for that source (`gitlore_staged_gitlink_refusal` in `scripts/lib/resolve-unresolvable.sh`). Trigger: actionable now.
