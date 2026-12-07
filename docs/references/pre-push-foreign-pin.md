# Foreign pin and url — decision D99

What `pre-push` refuses beyond publishing: a pushed tip whose memory pin the
memory remote's `live` lacks, or whose `.gitmodules` url names another
repository than memory's own origin. It extends the hook described in
[git-hooks.md](git-hooks.md). Read it while changing the hook's stdin handling,
the pin or url check, or the refusal text. The url comparison and display rules
are in [memory-remote.md](memory-remote.md) (D64, D80).

- **D99** — `pre-push` refuses, on any branch, a pushed tip whose memory pin
  `live` lacks or whose `.gitmodules` url differs from memory's origin

---

## Mechanism

A maintainer who merges locally a PR whose pin sits only on the contributor's
memory repo and pushes publishes a gitlink no clone resolves (`not our ref`, a
recursive clone exits 128); a rewritten url moves every clone's memory `origin`
after `git submodule sync`, and `/gitlore:push` then publishes there. The hook
reads its stdin whole into a variable first, since `gitlore_push_stores` runs
fetches, pushes and ssh that can consume it, skipping deleted refs and
non-commits. After the push returns, which leaves `origin/live` current, each
tip's gitlink must be `origin/live` or an ancestor; a pin memory's store lacks
counts as foreign. The gitlink is read at the path the tip's own `.gitmodules`
records for `submodule.gitlore-memory.path`, not this checkout's memory path:
the gitlore-memory entry is memory's identity, so a tip without `.gitmodules` or
without that entry has no memory and is skipped, and memory recorded under
another submodule name is not checked, by design. Memory with no remote skips
the pin check, as does a tip without the gitlink; only a tip is checked, because
a gitlink it no longer carries publishes nothing. The url `.gitmodules` records
must name the repository of the module store's `remote.origin.url` by
`gitlore_same_repo_url` (the D64 comparison, satisfied by install's https form
against its ssh origin); a relative url resolves against the base
`git submodule sync` uses, never the pushed remote. The module store is read
through `--git-common-dir`, so a worktree without memory checked out is checked
too, while its missing-checkout warning stays one, since a refusal there would
rest on a stale tracking ref. `git submodule set-url` then `sync` is the
deliberate move; a ref whose `.gitmodules` is behind a move memory already made
takes the other way, merging the change that moved it or committing memory's
current url on that ref, since `set-url` to the old url moves memory back. The
refusal names both. Urls print per D80, on the user's line only. No override
exists: a CI check, a post-merge warning, a config override or the remote
history's url each fail where the hook runs before publication; a forge
web-button merge never runs it.

## Decision — D99

**D99 — `pre-push` refuses a foreign memory pin or url on any branch**

The refusal runs in the hook because the hook is the one place that sees every
push from a clone, before publication, whatever tool made the merge. A forge
web-button merge never runs it and stays out of reach; the model does not
pretend otherwise.

## Rejected alternatives

**A CI check.** It runs after the push has published the gitlink, only where CI
is configured, and a clone that fetched in the meantime already has the broken
pin; the hook refuses before anything is public.

**A post-merge warning.** A post-merge hook does not fire on a conflicted merge
and cannot dispatch the merger, and a warning leaves the push free to publish
the pin it warned about.

**A one-shot config override.** A way through already exists without one: a
deliberate url move passes once `git submodule set-url` and `git submodule sync`
make the two urls equal, a stale ref passes once it records memory's current
url, and a pin passes once its commit reaches the memory remote's `live`. An
override adds surface that switches the check off for the case it exists to
catch.

**Comparing against the url the remote's history carries.** After a bad merge
that history carries the contributor's url, so the comparison would ratify the
change it is meant to refuse; memory's own `remote.origin.url` is the fixed
reference.
