- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox); the entry also emits the `gitlore-pre-push` wrapper, which retires the README's by-hand `emit-wrappers.sh` step, since the Vibe install runs outside any repo.

- Cross-repo parent merge for an outside contributor's PR carrying a memory pin or module URL. Plan: `plans/2026-12-17-cross-repo-parent-merge.md`. Trigger: the first such PR.

- Decide whether git's own error text goes to the user only everywhere, as `gitlore_tier_holds_gitlink` does through `gitlore_say_for_agent_or_user`. It reaches the agent raw from `memfetch_err` in `gitlore_resolve_check_pins`, `GITLORE_FETCH_OUT` in `gitlore_revert_lost_pin` and the reachability probe in `scripts/resolve.sh`; the push security review of 0.20.1 flagged the first two as a prompt-injection path. Trigger: my human partner's call.
