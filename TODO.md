- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox); the entry also emits the `gitlore-pre-push` wrapper, which retires the README's by-hand `emit-wrappers.sh` step, since the Vibe install runs outside any repo.

- Guard D79 (unresolvable pin) on the push path: before `gitlore_push_live` in `gitlore_push_stores`, require every tier gitlink in `$memhead` to be an ancestor of that tier's `live` just pushed (option P2). It catches a tier clone holding the commit as a loose object that the tier remote lacks, which `gitlore_tier_holds_gitlink` accepts. Adds surface. Plan: `plans/2026-12-17-d79-push-path-guard.md`. Trigger: a recorded producer of that state.

- Cross-repo parent merge for an outside contributor's PR carrying a memory pin or module URL. Plan: `plans/2026-12-17-cross-repo-parent-merge.md`. Trigger: the first such PR.

- Release `dev` through `edify:release`: it carries this session's commits (design-questions flush, cross-repo probes, D79 catch-up refusal, item-4 drop) and publishes the memory commit still unpushed.
