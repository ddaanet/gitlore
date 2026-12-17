# Pre-push refusal of a foreign memory pin or url

Decided 2026-12-05 (design question "Cross-repo parent-merge story",
plans/2026-12-17-cross-repo-parent-merge.md): the parent `pre-push` hook refuses
a push, on any branch, whose commits carry a memory pin the memory remote's
`live` does not hold, or change the memory submodule's url. No CI check; a merge
made on a forge's web button is out of reach and stays so.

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
3. **Url.** At each pushed tip, the url `.gitmodules` records for
   `GITLORE_SUBMODULE_NAME` must name the same repository as memory's module
   store's `remote.origin.url`, by `gitlore_same_repo_url`
   (scripts/lib/resolve-unresolvable.sh, the D64 comparison: https form,
   userinfo, trailing `/` and `.git`), which install's own `.gitmodules` form
   satisfies against the ssh origin it keeps; any other url refuses, naming
   both. A relative url is first resolved against the base `git submodule sync`
   uses, the current branch's upstream remote, else `origin`, never the remote
   being pushed to; with neither, the check is skipped. The module store is read
   through `--git-common-dir`, so the check runs in a worktree where memory is
   not checked out too, ahead of that branch's early exit. It is skipped when
   the module store does not exist, when memory has no usable remote
   (`gitlore_store_has_no_remote`, which also takes the placeholder url) and at
   a tip with no memory entry. A deliberate move passes without an override:
   `git submodule set-url` then `git submodule sync` makes the two equal, and
   moves the push transport to the recorded url's. The refusal names that
   sequence as the way through. Both refusals follow D80
   (docs/references/memory-remote.md): urls print through
   `gitlore_url_for_display`, and only on the user's line of
   `gitlore_say_for_agent_or_user`; the agent's line names the ref, the pin and
   the way through, and says the user has the urls. Approved by my human partner
   2026-12-06.
4. Worktree where memory is not checked out: the existing warning stays a
   warning (its check reads the module store without a fetch, so a refusal there
   would refuse on a stale tracking ref).
5. Tests: bats fixtures with bare parent and memory remotes and the hook wired
   as install does (the case-4 probe of 2026-12-05 built one), one per arm of
   contracts 1 to 4, plus a deliberate url move after a sync, a relative url, a
   GitHub install (https in `.gitmodules`, ssh origin) passing, and a push of
   several refs where one is bad and a memory with no remote. One test per
   refusal kind under `CLAUDECODE=1` pins the agent line: the ref, the way
   through, and no url.
6. Docs: `docs/references/branch-model.md` (the parent-merge bullet) and the
   pre-push node the hub names; the conclusion line in `docs/decisions.md` with
   "a CI check", "a post-merge warning", "a one-shot config override" and
   "comparing against the url the remote's history carries" as rejected
   alternatives.
