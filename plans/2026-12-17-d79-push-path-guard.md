# D79 on the push path

Trigger: the next design pass, or a report of a memory remote holding a pin no
tier remote has.

## Defect

`gitlore-push` publishes a memory HEAD whose tier pin no tier remote holds: with
another worktree's memory commit on `live` recording a tier commit only that
worktree's tier clone has, `checkout --detach live` here and a push send that
commit to memory's remote (exit 0, only the dirty-tier `NOT published` line).
D79 (unresolvable pin) is not enforced on the push path.

A refused memory push in the worktree race exits 0 with HEAD moved onto another
worktree's unpublished commit: `scripts/lib/resolve-push.sh` `behind` arm calls
`gitlore_merge_one_store`, whose root catch-up runs `checkout --detach live`
after `live` moved past the sent `$memhead` (found by the 0.20.0 release review;
the second test in `tests/push_live_race.bats` passes through it asserting only
status 0). It is the same D79 fork and is fixed with it.

## Reproduction

From the fixture of the last test in `tests/push_live_race.bats`, then push
again after the checkout.

## D59 adoption variant

`/gitlore:merge`'s D59 adoption of a `live` ahead of HEAD makes the same move.
Unprobed.

## Design fork

A guard enforcing D79 (unresolvable pin) on the push path. It adds surface, so
it needs my human partner's approval before code.
