# Foreign pin — decision D99

What `pre-push` refuses beyond publishing: a pushed tip whose memory pin the
memory remote's `live` lacks. It extends the hook described in
[git-hooks.md](git-hooks.md). Read it while changing the hook's stdin handling,
the pin check, or the refusal text. The url display rules are in
[memory-remote.md](memory-remote.md) (D64, D80).

- **D99** — `pre-push` refuses, on any branch, a pushed tip whose memory pin
  memory's `live` lacks

---

## Mechanism

A maintainer who merges locally a PR whose pin sits only on the contributor's
memory repo and pushes publishes a gitlink no clone resolves (`not our ref`, a
recursive clone exits 128). The hook reads its stdin whole into a variable
first, since `gitlore_push_stores` runs fetches, pushes and ssh that can consume
it, and skips deleted refs and non-commits. After the push returns, each tip's
gitlink must be the memory sha this run pushed or an ancestor of it, or, when
the run pushed no memory, `origin/live` or an ancestor of it (D105, in
[publishing-divergence.md](publishing-divergence.md)); a pin memory's store
lacks counts as foreign. The gitlink is read at the path the tip's own
`.gitmodules` records for `submodule.gitlore-memory.path`, not this checkout's
memory path: the gitlore-memory entry is memory's identity, so a tip without
`.gitmodules` or without that entry has no memory and is skipped, and memory
recorded under another submodule name is not checked, by design. A `.gitmodules`
blob that does not parse aborts the push in gitlore's words:
`git config --blob --get` exits 1 on a malformed blob as on a missing key, so
the blob is parsed whole with `--list` first, and a malformed one is never read
as a tip with no memory. A checkout whose working-tree `.gitmodules` names no
memory path (none registered, a branch from before gitlore, or a file that does
not parse) still runs the pin check when the module store exists, against the
store itself and publishing nothing: it fetches the store's `live` first, since
`gitlore_push_stores` does not run there to do it, and addresses the store as a
`--git-dir` that is its own `--work-tree`, since its `core.worktree` names a
memory checkout that may be gone and the parent's `.gitmodules` may not parse;
the missing-checkout warning reads the store the same way. With no module store
there is nothing pinned to check. Memory with no remote skips the pin check, as
does a tip without the gitlink; only a tip is checked, because a gitlink it no
longer carries publishes nothing. A memory origin `submodule sync` made has no
fetch refspec, so neither a bare `fetch origin live` nor a push moves its
`refs/remotes/origin/live`: every fetch of a store's `live` names that
destination explicitly (`GITLORE_LIVE_REFSPEC`), and a successful memory or tier
push sets it to the `live` it published where the gitdir is writable. A run that
pushed no memory and finds no such ref cannot judge any held pin, since
`merge-base` exits 128 on the missing ref; the hook refuses naming the fetch
that restores it:
`git -C <memory> fetch origin +refs/heads/live:refs/remotes/origin/live`, or,
when it runs against the module store, the same fetch addressed with `--git-dir`
and `--work-tree` on that store, quoted to run as printed. A worktree without
memory checked out keeps the missing-checkout warning, since a refusal there
would rest on a stale tracking ref. The url prints per D80, on the user's line
only. No override exists: a CI check, a post-merge warning or a config override
each fail where the hook runs before publication; a forge web-button merge never
runs it.

## Decision — D99

**D99 — `pre-push` refuses a foreign memory pin on any branch**

The refusal runs in the hook because the hook is the one place that sees every
push from a clone, before publication, whatever tool made the merge. A forge
web-button merge never runs it and stays out of reach; the model does not
pretend otherwise.

## Rejected alternatives

**A url check in `pre-push`** (the `.gitmodules` memory url against the module
store's origin). Its false refusals form an open set, and each class found was a
correct push refused: a relative url resolved against a remote the check
guessed, a spelling off github.com, an unsynced clone whose origin lags the
tracked url, the local-only placeholder url, a tag, and install's inactive
submodule. A return, once the need is established, is a pre-commit hook whose
remedy is fixing either diverging url by hand.

**A CI check.** It runs after the push has published the gitlink, only where CI
is configured, and a clone that fetched in the meantime already has the broken
pin; the hook refuses before anything is public.

**A post-merge warning.** A post-merge hook does not fire on a conflicted merge
and cannot dispatch the merger, and a warning leaves the push free to publish
the pin it warned about.

**A one-shot config override.** A way through already exists without one: a pin
passes once its commit reaches the memory remote's `live`. An override adds
surface that switches the check off for the case it exists to catch.
