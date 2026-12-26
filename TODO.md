- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox); the entry also emits the `gitlore-pre-push` wrapper, which retires the README's by-hand `emit-wrappers.sh` step, since the Vibe install runs outside any repo.

- Cross-repo parent merge for an outside contributor's PR carrying a memory pin or module URL. Plan: `plans/2026-12-17-cross-repo-parent-merge.md`. Trigger: the first such PR.

- Make a Mistral Vibe agent get the agent's text: `gitlore_say_for_agent_or_user` (`scripts/lib/log.sh`) knows an agent by `CLAUDECODE` alone, and Vibe 3.0.1 has no mention of that variable, so its agent gets the user's text, git's own hints included (remove the lock file). What to test instead is open: no marker of Vibe's was found by searching its install. Trigger: the next Vibe session, where `env` in its shell tool shows what it sets.

- Run `just test-unit` on macOS: the fixture template (`tests/helpers/template-store.bash`) and the filter over git's saved output have been run on Linux alone. Trigger: the next session on a Mac.
