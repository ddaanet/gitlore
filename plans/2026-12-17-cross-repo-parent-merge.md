# Cross-repo parent-merge story

Trigger: the first outside contributor's PR carrying a memory pin or module URL.
A tier pin held only on a remote branch other than `live` reads as unresolvable
at SessionStart and in `/gitlore:resolve`, which fetch `origin live` only (the
no-pin-loop plan); that is the same case and is designed with this one.

## Model

Design the cross-repo parent-merge story separately, on my human partner's
model: memory is a ratchet on live with a timeline apart from the code, so
copying or merging a parent branch ignores memory, and memory changes are
reviewed and merged separately. Their typical case: a contributor clones the
memory repos and submits a PR whose memory pin points at their own memory repo,
with a module URL pointing at it too.

## Probe results

Plain git 2.47 (probe script not kept): a PR with the pin only pulls fine, then
`git submodule update` fails with not our ref and a fresh recursive clone exits
128, until their memory is merged upstream; a PR with pin and URL pulls fine,
`git submodule update` fails until `git submodule sync`, which moves memory's
origin to their repo, and a fresh clone succeeds with origin on their repo.

Probed 2026-12-17, git 2.47.3, scratch repos over `file://` (scripts not kept):

- Publication: after `sync` moves memory's origin to the contributor's repo, a
  memory commit and the real `bin/gitlore-push` exit 0 with
  `published 1 commit(s)`; the contributor's `live` moves and upstream's does
  not. With memory's origin left upstream, the same push publishes upstream.
- Tier variant: the contributor's memory commit also moves a tier gitlink to a
  commit only on their tier fork. The maintainer's default `git pull` exits 1
  (`not our ref`, `Errors during submodule fetch: memory`) and does not merge;
  `git pull --no-recurse-submodules` merges. `submodule update --recursive`
  exits 128 until `sync --recursive` moves memory's origin, then exits 128 on
  the tier, since sync cannot reach the tier before memory is checked out at the
  new pin.
  - Tier url also changed in memory's `.gitmodules`: a second `sync --recursive`
    moves the tier's origin to the fork and `update` exits 0; a fresh
    `clone --recursive` exits 0 with the tier's origin on the fork.
  - Tier url unchanged: `update` and a fresh `clone --recursive` keep exiting
    128 on the tier, and the clone is left unusable.

Earlier probes: a branch checkout leaves memory's checkout alone and
`git add -A` then records local memory HEAD; a merge where only their side moved
the gitlink takes theirs silently; both sides moved stops with UU memory,
unaffected by merge=ours, -X ours or ignore=all.

## Gaps

Pre-push refuses a foreign memory pin (D99,
docs/references/pre-push-foreign-pin.md); nothing stops a foreign memory url
landing on main. The url check was removed; if it returns, once the need is
established, it is a pre-commit hook whose remedy is fixing either diverging url
by hand. The parent-merge conflict resolves to memory's own `HEAD`
(docs/references/branch-model.md); taking in fork memory is dropped. A
post-merge hook does not fire on a conflicted merge and cannot dispatch the
merger. A same-remote contributor's `git push origin feature` publishes their
memory commits to the memory remote's `live` before any PR review, even when the
parent remote then rejects the branch (probed 2026-12-05). That is the model:
write access to the memory remote authorizes pushing to `live`, and no memory
review is involved. A contributor without it would publish memory for
integration on a named branch of the memory remote rather than on `live`. How
such a branch is integrated is deferred until an outside contributor's memory
first arrives.

## Non-`live` tier pin

A tier pin held only on a remote branch other than `live` is the case named in
the trigger: it reads as unresolvable until the branch's integration is designed
with the story above.
