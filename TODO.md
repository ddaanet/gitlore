Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.

- Read-only memory gitdir: by reading only, `gitlore-push` may report a tier that is merely behind its remote as "already up to date". Probe with a bats case in tests/push_sandboxed_gitdir.bats and fix if it reproduces. plans/2026-12-09-brief-codex-push-unasked-and-false-success.md.

- After the plugin-dev 0.21.0 migration, on the next session started in this repo: check that `/hooks` lists the version guard and the two dogfood hooks once each, under `plugin-rig`. plans/2026-12-10-brief-migrate-plugin-dev-0.21.0.md.

- `tests/install_remote.bats` "auto mode with no gh leaves a local-only install" failed once in a full run on 2026-12-13, passed alone and in later gates; cause unknown. Actionable on its next failure.

- Memory publish race, by reading only: `gitlore_push_stores` reads memory's `live` after the tier loop, so a tier fact and memory committed from another worktree in between publish a tier gitlink the tier's remote does not hold. Probe with a bats case and fix if it reproduces. scripts/lib/resolve-push.sh.

- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox).

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) shipped in 0.15.0 on 2026-11-28. The 2026-12-02 recount found the labels before 10 of 10 summaries in sessions that had loaded the text, and 1 challenge in those 10, too few to judge the challenge rate. Left: on or after 2026-12-15 (about 40 such reviews), recount challenges per review; if the rate is not below the follow-up plan's 17% to 20% baseline, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; recount, filters and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

