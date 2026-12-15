Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.

- `tests/install_remote.bats` "auto mode with no gh leaves a local-only install" failed once in a full run on 2026-12-13, passed alone and in later gates; cause unknown. Actionable on its next failure.

- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox).

- Misleading error when a read-only memory gitdir has a tier behind its remote: `gitlore-push` prints "could not fetch memory from its remote" plus git's raw `FETCH_HEAD … Permission denied`, though the tier is the store behind. Actionable when `resolve-push.sh` error text is next touched or a user reports it. Reproduce with the read-only-gitdir case in `tests/push_sandboxed_gitdir.bats`.

- The HEAD/`live` refusal at `scripts/lib/resolve-push.sh:200` says "so nothing was published" though the tier loop already published the tiers, and its remedy (`checkout --detach live`) would put HEAD on a commit whose tier pin may be unpushed (D79 likely catches it, unverified). Actionable on the next report of that refusal; probe with a bats case first.
