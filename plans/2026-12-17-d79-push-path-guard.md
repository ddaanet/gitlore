# D79 on the push path: the published pin

Trigger: a recorded producer of a tier commit that this worktree's tier clone
holds as a loose object and the tier remote lacks.

## Defect

`gitlore_push_stores` pushes memory's `live` without asking whether the tier
remotes hold the tier commits `$memhead` records. `gitlore_tier_holds_gitlink`
accepts a local object and never asks the remote, so a worktree whose tier clone
holds the commit while the tier remote does not publishes a memory HEAD whose
pin no tier remote holds, exiting 0. The last test of
`tests/push_live_race.bats` builds that state. No normal operation is known to
produce it: each worktree has its own tier clone at
`.git/modules/<mem>/worktrees/<wt>/modules/<tier>`.

## Option P2

Before `gitlore_push_live "$mempath" "$memhead"` in `gitlore_push_stores`,
require every tier gitlink in `$memhead` to be an ancestor of that tier's `live`
just pushed. It adds surface, so it needs my human partner's approval before
code.

Rejected: P3, refusing in the behind arm only, which misses the D59 adoption
variant (`/gitlore:merge`'s adoption of a `live` ahead of HEAD).
