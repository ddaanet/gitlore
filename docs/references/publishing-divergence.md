# Publishing a divergence — decisions D75, D76, D86, D105

Why a divergence is published rather than carried, what the position report
hints because of it, and what publishes: a push publishes each store as soon as
it is ready (D75), the position line names `/gitlore:push` for any divergence,
`/gitlore:merge` only for a take that is a fast-forward (D76), and only
`/gitlore:push` publishes (D86). Those three share one argument. What a publish
is known by is the push's own result (D105). The divergence path they sit on,
`gitlore_reconcile_one` and the prepared merge, is in
[merge-and-resolve.md](merge-and-resolve.md); what `live` is and which side of a
merge is authoritative are in [branch-model.md](branch-model.md). The one-line
report of every store's position (D84) is argued in
[session-decisions.md](session-decisions.md); the table of what a module
reports, which it reads, is in [session.md](session.md).

- Publishing — **D75** a push publishes each store as soon as it is ready, a
  repaired tier included when a later store fails; a merge landed for a push is
  local and the rerun push publishes it · **D76** the position line names
  `/gitlore:push` for any divergence, a `HEAD` forked from local `live`
  included, and `/gitlore:merge` only when the take is a fast-forward plus the
  canned bookkeeping commit · **D86** only `/gitlore:push` publishes, a parent
  `git push` included; `/gitlore:resolve` lands locally, so a push that met a
  divergence is finished by pushing again; only install and add-tier create
  remotes
- Knowing what was published — **D105** `gitlore-push`'s report and `pre-push`'s
  pin check read the push's own result, never `origin/live`, which a read-only
  gitdir leaves stale

*Rejected:* ignoring the `update-ref` failure alone · silencing the read-only
errors by their text or with `2>/dev/null` · holding a repaired tier back until
memory can record it · resolve publishes what it lands · a no-publish mark on
the merge state · publishing from `/gitlore:merge` · hinting `/gitlore:merge`
for a divergence · hinting `/gitlore:resolve` for a `HEAD` forked from local
`live`.

---

## Mechanism — what a push published

A command sandbox can mount a store's gitdir read-only while its remote stays
writable: the push lands, and nothing local can record it.
`scripts/lib/resolve-push-result.sh` holds the one push every store goes
through, `gitlore_push_live`:
`git push --porcelain origin <sha>:refs/heads/live`, without `-q`, which drops
the status line of a successful push. A tier sends its `live`; memory sends its
HEAD, which the preflight found `live` on, because the memory store's worktrees
share `live` and another can commit onto it mid-push, recording a tier commit
only its own tier clone holds (`tests/push_live_race.bats`). Each successful
push appends `<old> <new> <store path>` to the file `GITLORE_PUSH_RECORD` names:
`<old>` is the remote's tip from the status line, `-` for a branch the push
created, `<new>` the pushed sha when the remote was up to date. It is a file
because a tier push runs inside `$(...)`. One run can push a store more than
once, so the range a store moved is the first `<old>` to the last `<new>`.

`push-memory.sh` reports a store as published from that range. For a store it
sent nothing to, a remote tip that the store's `live`, or its HEAD when it had
no `live`, did not hold before the run is someone else's, brought in by the
run's fetch or take, and suppresses the "already up to date" line. `pre-push`
judges each pin against the memory sha this run pushed, and against
`origin/live` when it pushed none.

Before a fetch or an `update-ref` of `origin/live`, the push path tests that the
store's git common dir is writable (`gitlore_store_writable`) and skips the call
when it is not, so git prints no `FETCH_HEAD` or `update_ref failed` error and
`origin/live` stays stale. The push then runs against the remote's own refs; a
refusal for ancestry is not classified against the stale ref and runs no take,
whose fetch would fail: it names the store and its read-only gitdir.

`tests/push_sandboxed_gitdir.bats` covers both entry points with the gitdirs
read-only.

## The argument

**Pushing your divergence is what puts you back on `live`.** A store whose
history has diverged from its remote's `live` holds a merge that only a
publication makes the remote's own. Left local, that merge is not on the
remote's `live`, so the next upstream update diverges again and is merged again,
at every update, where a store that had published would read as behind and take
it as a fast-forward. A divergence is therefore a tax on every later upstream
update until it is pushed, and the pushing is what ends it: the push prepares
the merge, `/gitlore:resolve` lands it locally, and the rerun push publishes it
and leaves the store on `live`.

Races are not routine, but they must be expected. Git is distributed, so another
checkout can publish between any fetch and any push, and a divergence can appear
during a run that began in sync. The design treats a divergence as an ordinary
state to resolve and publish, not as a fault to prevent.

The only exception to "a divergence names `/gitlore:push`" is a take that is a
fast-forward plus the canned bookkeeping commit.

## Decisions — D75, D76, D86, D105

**D75 — A push publishes each store as soon as it is ready**

A tier repaired inside a push goes to its own remote at once, even when a later
tier or memory then fails and the push as a whole does not finish. The tier is a
store in its own right, with its own remote, and its resolution is good whatever
the stores after it do. A tier merge that a push prepared lands locally, whether
the push ran from `/gitlore:push` or from the `pre-push` hook, and the rerun
push publishes it, tier before memory.

My human partner's call, on the question of pushing tiers as soon as possible
knowing a later tier or memory may fail the push: "That being DVCS, you cannot
rule out races, so yes, expect divergence popping up during operation. And when
tier divergences are resolved, push them as soon as they are ready. That's
important, pushing your divergence is what puts you back on live. Unpushed
divergence has to be remerged at each remote update, instead of fast-forward."
And of `/gitlore:merge`: "Merge is for incoming, no publish."

A tier repair that rests on a root problem is the case the suite pins: the
repaired tier reaches the tier's remote and not memory's
(`tests/push_tier_publication.bats`, "reaches the tier's remote and not
memory's").

**D76 — A divergence names push; merge only when the take is a fast-forward**

The rule is my human partner's: "If there is a divergence, the hint is always
push. Only suggest merge when it is possible to only ff (+canned commit). Why:
divergence makes ff impossible, that's a tax on all future upstream updates. So
push, and after the next local update, hint gitlore:merge to ff."

`/gitlore:merge` is hinted only when the take is a fast-forward plus the canned
bookkeeping commit (D49). `/gitlore:push` prepares the merge for a divergence
and, run again once the merge has landed, publishes the merged result:
`gitlore_reconcile_one` (`scripts/lib/resolve-merge-stores.sh`) for `HEAD`
against local `live`, and the push's divergence path for the remote. After it
the store is back on `live`, the next upstream update reads as older, and the
hint is `/gitlore:merge`, which fast-forwards.

A `HEAD` forked from local `live` is a divergence and hints `/gitlore:push` too,
with or without a remote.

**D86 — Only push publishes; resolve lands locally**

`/gitlore:push` publishes, and a parent `git push` counts as push: its
`pre-push` hook runs the same `gitlore_push_stores`. `/gitlore:merge` publishes
nothing, and `/gitlore:resolve` repairs and lands. A landing, memory or tier and
whoever prepared the merge, ends after the local move of `live` to the merge
commit with `gitlore: merged without publishing. Run /gitlore:push to publish.`
and exit 0; a refused move exits 1 before that line, leaving what
[merge-and-resolve.md](merge-and-resolve.md) describes. One rerun path serves
every entry: a push that met a divergence is finished by pushing again, and a
remote that moved during a synthesis is met by the next push, which prepares the
next merge.

The default `resolve.sh` run moves no remote ref. It runs each store's local
gate before its remote gate, prepares a merge for a diverged store, and for a
store only ahead prints
`gitlore: <store> is ahead of its remote. Run /gitlore:push to publish it.`,
`<store>` being `memory` or `tier '<name>'`. No skill text chooses a command by
who invoked it, because the script names `/gitlore:push` in every case.

Remotes follow the same rule. Install and add-tier create remotes; push, resolve
and every other entry point create none. A memory store with no remote, or a
placeholder one, stays local by choice and is reported as such with no command
named, since a store without a remote is a decision and not a defect. A tier
with no remote is not treated alike: a push stops on it with exit 1, because a
tier exists to be shared. A wired remote with no `live` gets its first `live`
from `/gitlore:push`.

The rule is my human partner's: only `/gitlore:push` publishes. A landing that
published according to who prepared the merge would make its outcome depend on
who started it.

**D105 — What was published is read from the push itself**

`origin/live` is a local record of the remote, written only where the gitdir is
writable. Read as evidence of a publish, a stale one turns a successful push
into "nothing needed publishing" in the report, and into "its memory pin is not
on the memory remote's live" in `pre-push`, which then blocks a parent push
whose pointer the remote already holds. The push's own exit status and porcelain
line are true wherever the remote took the commits.

## Rejected alternatives

**Ignoring the `update-ref` failure alone.** The push exits 0 and reports that
every store was already up to date for a run that published, and `pre-push`
still refuses the pin against the stale `origin/live`.

**Silencing the read-only errors by their text or with `2>/dev/null`.** Either
hides the same command's other failures; testing that the gitdir is writable
skips only the calls that cannot succeed.

**Holding a repaired tier back until memory can record it.** The push would
publish nothing until every store is ready, so a failure in a later store
strands the resolution of an earlier one, and the next run merges it again
(D75).

**Publishing from `/gitlore:merge`.** `/gitlore:merge` is for incoming and
publishes nothing; publishing is `/gitlore:push`, which takes upstream first
under D59 and so already covers a divergence (D75).

**Hinting `/gitlore:merge` for a divergence.** The merge lands but stays
unpublished, so every later upstream update merges again instead of
fast-forwarding (D76).

**Hinting `/gitlore:resolve` for a `HEAD` forked from local `live`.** Resolve
lands the merge and stops, so the divergence it repairs stays unpublished; the
hint names the command that ends it, `/gitlore:push` (D76, D86).

**Resolve publishes what it lands.** A landing's outcome would depend on who
prepared the merge, and a repair run by hand would send commits to a remote the
user only asked to repair locally (D86).

**A no-publish mark on the merge state.** The mark routed every landing by
whoever prepared it, which exists only because resolve sometimes publishes; with
no landing publishing there is nothing to mark (D86).
