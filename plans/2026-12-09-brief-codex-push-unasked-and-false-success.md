# Under Codex, gitlore pushed unasked and a sandboxed push reported success

Status, 2026-12-13: promoted from `inbox/`. The brief follows as received; what
a probe established and what is left come after it. Both open items wait for a
decision, so this plan has no steps yet.

From a handoff-plugin session, 2026-12-09. Two findings about gitlore's own
skills, seen while live-testing the handoff plugin's Codex port with gitlore
0.17.0 installed from a Codex-format marketplace (codex-cli 0.163.0). The
evidence is
`/Users/david/code/handoff/plans/reports/2026-12-05-codex-live-smoke.md`, "Check
4b" and "Check 4c". Each is one to three runs, not a measured rate.

## 1. The agent ran `gitlore-push` after `gitlore-commit`, unasked

After the user approved a memory commit ("Approved, commit it."), the commit
landed and the agent then requested `gitlore-push` ("May I publish the approved
memory commit…") and, once the user accepted, published. Nobody had asked for a
push. It happened in check 4b run 2 and check 4c run 2. The handoff plugin's
directive says only to commit through `gitlore:commit`, so the push came from
gitlore's skill text acting under Codex. I did not read whether `gitlore:commit`
tells the agent to push; that is yours to check. The user-facing consequence:
approving a commit under Codex can end with a publish request the user did not
expect.

## 2. A sandboxed `gitlore-push` exits 0 and says everything is up to date

In check 4c run 2, the first `gitlore-push` ran inside Codex's default
`workspaceWrite` sandbox, where the parent's `.git` is mounted read-only. It
printed
`error: cannot open '…/.git/modules/gitlore-memory/FETCH_HEAD': Read-only file system`,
then `gitlore: every store was already up to date; nothing needed publishing.`,
and exited 0. The commit had not been published. The retry with escalated
permissions did publish. So a failed fetch is read as "nothing to push", a false
success the agent has no reason to retry.

## What to decide

Whether the push request is intended, and whether a push whose fetch failed may
report success. No fix is proposed here.

## Probe, 2026-12-13

Shape: the memory gitdir read-only, the remote a writable local path.

- v0.17.0 publishes, exits 0 and says "every store was already up to date". The
  commit is on the remote, so "had not been published" does not reproduce for
  this shape.
- v0.18.0 publishes, then exits 128 on git's raw "update_ref failed". No false
  success, but a failure reported for a publish that happened.
- An unreachable remote exits 1.

Unreleased `dev` was not probed, and it changes `scripts/lib/resolve-push.sh`
since v0.18.0.

The brief's runs differ from the probe: the whole parent `.git` was read-only,
under Codex's `workspaceWrite` sandbox with network access off. Check 4c's
remote was a local bare repository (handoff's report, "Check 4c"). That report
does not show how "had not been published" was observed.

## Open: wording the v0.18.0 failure

A sandboxed push that reaches the remote ends in a raw git error and exit 128,
so the agent reads a completed publish as failed. Undecided: whether gitlore
words that failure.

## Open: the unasked push

`skills/commit/SKILL.md` does not tell the agent to push. The unverified
candidate is the `gitlore:push` description's trigger, "at the end of a session
that committed memory but makes no parent push": both observed sessions
committed memory and made no parent push. The trigger is there on purpose, for
the gap D20 (standalone push entry point) describes in
`docs/references/memory-entry-points.md`. No run tested whether removing or
narrowing it stops the push request. Undecided: whether the request is wanted.
