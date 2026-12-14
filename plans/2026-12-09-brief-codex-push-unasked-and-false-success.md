# Under Codex, gitlore pushed unasked and a sandboxed push reported success

Status: the sandboxed publish is implemented (D105,
`docs/references/publishing-divergence.md`). What is left is under "The unasked
push". The brief follows as received, then the probes of the code before D105.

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

The brief's runs differ from the probe: the whole parent `.git` was read-only,
under Codex's `workspaceWrite` sandbox with network access off. Check 4c's
remote was a local bare repository (handoff's report, "Check 4c"). That report
does not show how "had not been published" was observed.

## Probe before D105, 2026-12-14

Shape: the memory gitdir `chmod a-w` (tiers included), writable local bare
remotes, `pre-push` run directly with a ref line on stdin. "Patched" adds
`|| true` to the two `update-ref refs/remotes/origin/live live` lines in
`scripts/lib/resolve-push.sh`. Fetch refspec present or absent made no
difference.

- `dev`, `gitlore-push`: the commit reaches the remote, exit 128. The exit comes
  from memory's own `update-ref`; in the tier runs memory had a commit to push
  too. A tier's failed `update-ref` does not abort, its push being called under
  `if !`.
- Patched, `gitlore-push`: exit 0, then "every store was already up to date;
  nothing needed publishing" for a run that published. The report compares
  `origin/live` before and after, and it cannot move.
- `dev` and patched, `pre-push`: the commit reaches the remote, then exit 1,
  "its memory pin is not on the memory remote's live", which is false. The hook
  calls `gitlore_push_stores` under `||`, so the failed `update-ref` does not
  abort it, and the pin check reads the stale `origin/live`.
- Every run prints git's `FETCH_HEAD` and `update_ref failed` lines.

Not probed: a local-only memory store with a tier. By reading, `gitlore-push`
there exits 0 and says nothing needed publishing after publishing the tier, and
`pre-push` skips the pin check.

## The sandboxed publish

With a store's gitdir read-only and its remote writable, `gitlore-push` exits 0
and reports what each store published, and `pre-push` lets the parent push
through, for memory and tiers, a local-only memory with a shared tier included
(`tests/push_sandboxed_gitdir.bats`). The fixtures use `chmod -R a-w`; no run
under Codex's sandbox has checked it.

## The unasked push

The push request is unwanted: the parent's pre-push hook is the primary
publication path, and the `gitlore:push` description triggers on a request alone
(D20). No Codex run has checked that this stops the request.
