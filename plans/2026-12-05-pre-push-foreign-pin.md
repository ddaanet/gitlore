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
   (`<local ref> <local sha> <remote ref> <remote sha>` per line) instead of
   ignoring it. Deleted refs (local sha all zeros) are skipped.
2. **Pin.** For each pushed sha, after `gitlore_push_stores` has published
   memory's own `live`, the gitlink at `<sha>:<mempath>` must be an ancestor of
   memory's `origin/live`, or equal to it. Otherwise the push is refused, naming
   the pin and saying the commit must reach the memory remote's `live` first.
   Only the tip of each pushed ref is checked, not every commit in the range: a
   gitlink the tip no longer carries publishes nothing a clone checks out.
3. **Url.** The push is refused when the pushed commits change the
   `gitlore-memory` url in `.gitmodules` against what the remote already has:
   the url at each pushed tip is compared with the url at the boundary commits
   of `git rev-list <sha> --not --remotes=<remote>`. A `.gitmodules` with no
   memory entry at the boundary (the install's first push) is no change.
4. Worktree where memory is not checked out: the existing warning stays a
   warning (its check reads the module store without a fetch, so a refusal there
   would refuse on a stale tracking ref).
5. Tests: bats fixtures with bare parent and memory remotes and the hook wired
   as install does (the case-4 probe of 2026-12-05 built one): a pin on a named
   branch is refused; a pin on `live` passes; a url change is refused; an
   install's first push passes; a branch delete passes; the uninitialized
   worktree still only warns.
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
- **Pin check without a fetch.** Contract 2 trusts `origin/live` as
  `gitlore_push_stores` just left it, which it fetched or pushed; to confirm in
  reading before implementing.
