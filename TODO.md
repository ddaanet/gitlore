Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.

- Codex sandboxed push: with a read-only memory gitdir and a memory remote, `dev` publishes, then `gitlore-push` exits 128 and `pre-push` refuses the pin as unpublished. Make both succeed quietly, reporting from the push's own result (approved). plans/2026-12-09-brief-codex-push-unasked-and-false-success.md.

- After the plugin-dev 0.21.0 migration, on the next session started in this repo: check that `/hooks` lists the version guard and the two dogfood hooks once each, under `plugin-rig`. plans/2026-12-10-brief-migrate-plugin-dev-0.21.0.md.

- `tests/install_remote.bats` "auto mode with no gh leaves a local-only install" failed once in a full run on 2026-12-13, passed alone and in later gates; cause unknown. Actionable on its next failure.




- Agent-wired pre-push hook (D103), release: the five steps of plans/2026-12-09-agent-wired-hooks.md are committed on `dev`; release them through edify:release when my human partner asks for it.

- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox).

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate is not below the follow-up plan's 17% to 20% baseline, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

