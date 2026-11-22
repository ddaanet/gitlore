# Probe: the second-pass no-`live` skip in `gitlore_push_stores`

Date: 2026-11-22. Code probed: `dev` at
8cdeaed0f02422ff33ced88681e4e939eead3cb6, in a scratch clone.

## The question

`gitlore_push_stores` (scripts/lib/resolve-push.sh) walks the mounted tiers
twice. The first pass gives each tier a `live`, publishes it, and can run a take
mid-loop. The second pass, after the loop, pushes any tier whose `live` is not
contained in `origin/live`; it opens with a skip for a tier that has no `live`
at all:

```bash
git -C "$tierpath" rev-parse -q --verify live >/dev/null || continue
```

The skip is at resolve-push.sh:163 (TODO.md cited :173). TODO.md kept it because
removing it was unproven: no state the tooling produces seemed to reach it. The
one candidate, by reasoning only, was a take inside the loop moving root onto a
commit whose `.gitmodules` registers a tier at a path that already holds a
checkout. Without the skip, that would get a refused `push origin live`. The
repo's rule is "write no code that is not needed": a guard against a state
nothing produces goes, and a guard a normal path reaches gets a test that pins
it.

## Method

- The work ran in a scratch clone of the checkout at the commit above. Nothing
  ran against the checkout's own `memory/`.
- The probe was a bats file using the existing push fixtures (`take_base_store`,
  `make_tier_remote`, `push_tier_fact`). The scenario's state was built from
  normal operations only: `git clone`, `git submodule add`,
  `git submodule update --init`, commit, and push. No `reset --hard`, no
  `update-index --cacheinfo`, no deleted branches.
- Each scenario ran through both entry points into `gitlore_push_stores`:
  `scripts/push-memory.sh` (`/gitlore:push`) and `scripts/git-hooks/pre-push`.
- The whole file ran twice: once with the skip in place, and once with
  resolve-push.sh:163 deleted from the scratch clone's copy (restored after).

## What creates, moves and removes `live`

Creates `live`:

- `gitlore_ensure_live`, resolve-sync-memory.sh:65-67, makes `live` from HEAD
  when it is absent. Called by the push's first pass (resolve-push.sh:60), by
  resolve-sync-memory.sh:22 and by resolve.sh:284. Normal. It covers every tier
  a fresh `clone --recurse-submodules` or a session start checked out, provided
  the tier is listed and checked out when the first pass reaches it.
- add-tier.sh:224, `fetch origin live:live`. Normal. When the tier remote has no
  `live` the fetch fails, but the tier is listed in `.gitmodules`, so the next
  push's first pass creates `live`.
- add-tier-seed.sh:48 (the seed repo of a created tier), init-submodule.sh:155
  and session-start.sh:183-184 (the memory root only). Normal. None of these is
  a tier checkout.
- resolve-merge-stores.sh:216, a take's `push . $remote:refs/heads/live`,
  creates `live` if absent. Normal. A take only visits tiers listed in the same
  `.gitmodules`.

Only moves an existing `live`: resolve-merge-stores.sh:280 (the stranded-live
repair), resolve-adopt.sh:136, continuation.sh:229, resolve-unresolvable.sh:267,
and cross-rewrite.sh:75 (`update-ref` with the old value). All normal.

Removes or renames `live`: nothing. A grep of scripts/, bin/ and hooks/ for
`branch -d/-D/-m` and `update-ref -d` hits only the pending-merge ref
(resolve.sh:92, resolve-recovery.sh:158) and `refs/gitlore/rewrites`
(record-rewrite.sh:95).

## What creates a tier checkout

- add-tier.sh:197, `submodule add`. Normal. The tier is listed from that moment
  on, so the first pass covers it. add-tier refuses a path that already exists
  (add-tier.sh:162).
- session-tiers.sh:37, `submodule update --init` for a listed tier with no
  checkout. Normal. It creates no `live`. It runs at session start, not inside a
  push.
- A take's root move, `checkout -q --detach` (resolve-merge-stores.sh:139 and
  :224), does not recurse into submodules. A tier path new in `.gitmodules`
  comes out as an empty directory with no `.git`, which the `.git` check at
  resolve-push.sh:162 skips before the `live` line.

Since nothing removes `live`, a tier reaches the second pass with no `live` only
when it becomes listed, or checked out, after the first pass has passed it. The
first pass reads `.gitmodules` once, at loop start.

## Scenarios and results

The shared setup is `other_checkout_mounts_beta`. This checkout's memory mounts
tier alpha. Another checkout of the project clones the memory remote, mounts
tier beta with `submodule add`, takes alpha's new upstream commit and pushes
memory. Alpha's remote meanwhile holds a fact this checkout lacks, so this
checkout's alpha push is refused as behind (resolve-push.sh:93-111), and the
take moves root onto the commit that mounts beta.

### 1. Normal path: the take mounts a new tier

- Entry points: `push-memory.sh` and `pre-push`.
- With the skip: exit 0 from both.
- Without the skip: exit 0 from both.
- Output, identical in all four runs:

  ```text
  gitlore: tier 'alpha' — fast-forwarded to <sha>
  gitlore: memory — fast-forwarded to <sha>
  ```

- End state: beta is listed in `memory/.gitmodules`, and `memory/beta` is an
  empty directory with no `.git`. The `.git` check at :162 skips it in both
  passes, so the `live` line is never evaluated.

This is the TODO's candidate without its precondition. A normal take never
leaves a checkout at the new path.

### 2. Hand-made: a plain clone already at the path

- Built by `git clone <beta remote> memory/beta` before the push: a checkout
  that no `.gitmodules` lists, with no local `live` (the clone's branch is
  `main`).
- Entry points: `push-memory.sh` and `pre-push`.
- With the skip, and without it: exit 1 from both.
- Output, identical in all four runs:

  ```text
  gitlore: memory has uncommitted changes, so its remote was left untouched. Commit them (approved summary, then a memory commit) and run /gitlore:merge again.
  gitlore: tier 'alpha' — fast-forwarded to <sha>
  gitlore: composed memory/MEMORY.md
  gitlore: the memory store has other uncommitted changes, so the moved alpha pointer and the recomposed root index were staged rather than committed. They land in a commit of their own when the next approved memory commit runs, or in that commit when the memory store holds no other change of its own.
  ```

- End state: root not moved, beta still without `live`.

The untracked directory makes root dirty, so the root take refuses, and the
second pass is never reached.

### 3. Hand-made and hidden: the same clone, excluded from status

- Built as scenario 2, plus `/beta/` appended to the memory store's
  `info/exclude`, so the clone no longer dirties root.
- With the skip:
  - `pre-push`: exit 0, output as scenario 1. Root moved onto the other
    checkout's commit, and beta was left on `main` with no `live`. Memory
    published a beta gitlink that the other checkout had already pushed to
    beta's remote.
  - `push-memory.sh`: exit 0, same output and end state.
- Without the skip:
  - `pre-push`: exit 1. The run printed:

    ```text
    fatal: Not a valid object name live
    gitlore: pushing tier 'beta' failed, and not because of divergence. git said:
    error: src refspec live does not match any
    error: failed to push some refs to '<tmp>/.bare-beta.git'
    gitlore: tier 'alpha' — fast-forwarded to <sha>
    gitlore: memory — fast-forwarded to <sha>
    ```

    The `fatal:` line is `merge-base --is-ancestor live origin/live` at :164.
    The refusal is `gitlore_report_tier_push_failure`'s generic branch, which
    names no remedy.
  - `push-memory.sh`: exit 0, same as with the skip.

This is the only state probed that reaches resolve-push.sh:163.

## Why the two entry points differ

`push-memory.sh` runs `gitlore_take_tiers` (push-memory.sh:96) and the root
reconcile before it calls `gitlore_push_stores`. Alpha is taken there, so by the
time the loop runs alpha is no longer behind, and no take happens inside the
loop. Root's own catch-up is then the memory push's behind arm
(resolve-push.sh:250-258), which runs after both tier passes. A root move
through `push-memory.sh` therefore never lands between the two passes.

`pre-push` calls `gitlore_push_stores` directly (pre-push:61). The behind tier's
take inside the loop (resolve-push.sh:111) runs `gitlore_merge_stores`, which
moves root before the second pass.

## Verdict

**Reached only by hand-made state.** No normal operation leaves a tier checkout
with no `live` at the second pass:

- nothing removes `live`;
- the first pass creates it for every listed checkout;
- a take inside the loop that registers a new tier leaves it unmaterialized.

The one state that reaches the skip needs a hand clone into the store, hidden
from git status, at the path an upstream mount later registers. It is reached
only through `pre-push`.

## What removal would do

In that state, deleting :163 turns a silent skip (exit 0, the tier left as it
was, nothing of it published, because nothing in it is ours) into a failed
parent push. The message is "pushing tier 'beta' failed, and not because of
divergence", with git's `src refspec live does not match any`. No existing
refusal names a remedy for it. Keeping the skip costs one line. Removing it fits
the repo's rule but leaves this state with a remedy-less refusal. Adding a
refusal that names a remedy is new surface, so it is a design fork for my human
partner.

## Unsettled

- **Two gitlore runs at once.** A session start in another terminal runs
  `submodule update --init` (session-tiers.sh:37), which creates no `live`, on a
  tier that is listed but not checked out. If that happens between the push's
  two passes, the tier reaches :163 exactly as in scenario 3. This was not
  probed. Two kinds of evidence would settle it:
  - a fixture that runs the session start's init from a git wrapper between the
    two passes, and records the push's exit and message with and without the
    skip;
  - a ruling that concurrent gitlore runs are out of scope, which would put the
    race outside the guard's job.
- **`submodule.recurse=true` with `submodule.<name>.active` set.** With both set
  in user config, the root take's `checkout --detach` might materialize a newly
  registered tier mid-loop with no `live`. This was not tried. A fixture setting
  both before scenario 1, checking whether `memory/beta/.git` exists after a
  `pre-push` run, would settle it.

## Open decision

Whether two gitlore runs at once are in scope is my human partner's call, and it
is open. If they are, the race above is a path that reaches the skip, and it
needs the probe described there. If they are not, the skip guards only hand-made
state.

## The parked probe file

`push_second_pass_no_live.bats.parked`, beside this document, is the probe file
as it ran. The `.parked` suffix keeps it out of test discovery.

- It prints its findings to fd 3 (`record`, and the `live in beta after` and
  `root HEAD is other_root` lines).
- It asserts only scenario 1 (exit 0, alpha and root taken, beta listed but not
  checked out) and the precondition of scenario 2 (no `live` in the clone).
  Scenarios 2 and 3 assert nothing: the hidden case's exit and message are
  recorded, not pinned.
- It was run with bare `bats`, to read the fd-3 output, not through
  `plugin-dev/run-bats.sh`.
- To serve as a test, scenario 3 would need its exit status and message asserted
  for whichever outcome my human partner chooses.

## The concurrent-init race, probed

`tests/push_second_pass_tier_initialised.bats` stages it from the test side
only. Two tiers are published, beta is left listed with no checkout and no
module dir, and a `git` shim on `PATH` runs `git submodule update --init beta`
once, just before the second walk's `.gitmodules` listing (the first listing
after alpha's first-pass push). Beta's first-pass turn was a `.git` skip, so
beta reaches the second pass checked out with no `live`, as in scenario 3.

Through both `push-memory.sh` and `pre-push`:

- With the skip: exit 0, beta's remote `live` unmoved, no refused push.
- With the second pass's `rev-parse -q --verify live || continue` deleted: both
  entry points exit non-zero, so both tests are red on the status assertion.

The race is reached by two gitlore runs at once, so the skip is not only
hand-made-state insurance. The second open item (`submodule.recurse` with
`.active`) is still unprobed. The `live` beta ends with is made by a later
`gitlore_ensure_live`, so the test does not assert its absence.
