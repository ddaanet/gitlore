# Pre-push refusal of a foreign memory pin or url

Decided 2026-12-05 (design question "Cross-repo parent-merge story",
plans/2026-11-23-design-questions.md): the parent `pre-push` hook refuses a
push, on any branch, whose commits carry a memory pin the memory remote's `live`
does not hold, or change the memory submodule's url. No CI check; a merge made
on a forge's web button is out of reach and stays so.

## Problem

A maintainer merges, locally, a PR whose memory pin points at a contributor's
memory commit that is not on the memory remote's `live` (it sits on their own
repo or on a named branch). Pushing that merge publishes a gitlink no clone can
resolve: every other clone's `git submodule update` fails with "not our ref" and
a fresh recursive clone exits 128, until someone integrates the commit into
`live`. A PR that also rewrites the `.gitmodules` url moves every clone's memory
`origin` to the contributor's repo after `git submodule sync`, and
`/gitlore:push` then publishes there.

## Contract

1. The hook reads git's pre-push stdin
   (`<local ref> <local sha> <remote ref> <remote sha>` per line) whole, into a
   variable, before anything else runs: `gitlore_push_stores` runs fetches,
   pushes and ssh, any of which can consume it. Deleted refs (local sha all
   zeros) are skipped; each local sha is peeled with `^{commit}` and a
   non-commit is skipped.
2. **Pin.** Skipped when memory has no remote (`gitlore_push_stores` returns 0
   then without touching `origin/live`). Otherwise, after `gitlore_push_stores`
   returns 0, which leaves `origin/live` current through its push or its take,
   the gitlink at `<tip>:<mempath>` of each pushed tip must be `origin/live` or
   an ancestor of it. A tip with no gitlink there is skipped. A pin memory's
   store does not hold is the foreign case itself and is refused like a pin off
   `live`; `merge-base --is-ancestor` exiting 128 must not abort the hook under
   `set -e`. The refusal names the ref and the pin and says the commit must
   reach the memory remote's `live` first. Memory's own `live` is already
   published by then, which the write-access model allows. Only the tip of each
   ref is checked: a gitlink the tip no longer carries publishes nothing a clone
   checks out.
3. **Url.** The commits being pushed are `<tip> --not <remote sha>` when the
   remote sha is non-zero and present locally, else
   `<tip> --not --remotes=<remote>` when the push names a remote, else every
   commit reachable from the tip (a push to a bare url, which therefore also
   refuses any url move ever made in history; the override below covers it).
   Each of those commits that touches `.gitmodules` has its `gitlore-memory` url
   compared with its first parent's; any difference refuses. A commit whose
   parent has no memory entry, or that has no parent (a root, a shallow graft),
   is no change. A change reverted inside the range still refuses.
4. Worktree where memory is not checked out: the existing warning stays a
   warning (its check reads the module store without a fetch, so a refusal there
   would refuse on a stale tracking ref).
5. Tests: bats fixtures with bare parent and memory remotes and the hook wired
   as install does (the case-4 probe of 2026-12-05 built one), one per arm of
   contracts 1 to 3 and 4, plus a push of several refs where one is bad and a
   memory with no remote.
6. Docs: `docs/references/branch-model.md` (the parent-merge bullet) and the
   pre-push node the hub names; the conclusion line in `docs/decisions.md` with
   "a CI check" and "a post-merge warning" as rejected alternatives.

## Open

- **Deliberate url move.** A maintainer who moves the memory remote
  (`git submodule set-url`) is refused too, and `--no-verify` is not an answer.
  Options: a one-shot `git -c gitlore.allowMemoryUrlChange=true push`, or
  refusing only a url that differs from memory's own `remote.origin.url`
  (relative urls in `.gitmodules` need resolving against the parent's remote for
  that comparison). Default: the config override.
