Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.

- `tests/install_remote.bats` "auto mode with no gh leaves a local-only install" failed once in a full run on 2026-12-13, passed alone and in later gates; cause unknown. Actionable on its next failure.

- Unwired-clone notice on harnesses without SessionStart (Vibe): add gitlore's entry once a claude-plugin-dev dist tag ships the shared session-start runner (brief dated 2026-12-10 in its inbox).

- Push failure messages are misleading in two places in `scripts/lib/resolve-push.sh`: a read-only memory gitdir with a tier behind its remote prints "could not fetch memory from its remote" plus git's raw `FETCH_HEAD … Permission denied`, though the tier is the store behind; and the HEAD/`live` refusal at line 200 says "so nothing was published" though the tier loop already published the tiers, with a remedy (`checkout --detach live`) that may land HEAD on an unpushed pin (D79 likely catches it, unverified). Actionable when this error text is next touched or a user reports either; probe with bats first. Read-only-gitdir case: `tests/push_sandboxed_gitdir.bats`.
