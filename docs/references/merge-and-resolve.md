# Merge and resolve

The divergence path end to end: the two skills that walk it. What `live` is,
which side of a merge is authoritative and the detached-at-`live` branch model
are in [branch-model.md](branch-model.md). The decisions that argue for it are
in [merge-and-resolve-decisions.md](merge-and-resolve-decisions.md); this file
is what you need while running or changing a merge.

---

## Mechanism

### The `resolve` skill

Semantic merge of a diverged store. Self-triggering: a merge or push that fails
with `gitlore: memory merge prepared` on stderr carries everything the skill
needs, so the agent invokes it without being asked. It is also invocable as
`/gitlore:resolve` for the three entries where no directive reached an agent — a
health check after a compaction, a fresh session, or a divergence surfaced by a
`git push` the user ran in their own terminal.

The division of labour is D7's: the script decides, the agent writes prose.

1. **A divergence yields.** Whichever script meets it calls
   `gitlore_yield_merge`, which prepares the merge, writes a state file into the
   diverged store's gitdir, and emits the directive on stderr. Preparation pins
   the pending commit at `refs/gitlore/pending`, checks the authority out
   detached (so it becomes the merge's first parent, D6), merges the pending
   commit in with `merge.conflictStyle=diff3`, and re-merges every index file
   entry-wise (D44). Before the checkout it requires of every mounted tier that
   it holds each side's gitlink and descends it, and after the merge it stages
   each tier's `HEAD`, so the merger is asked nothing about a gitlink
   ([take-and-compose.md](take-and-compose.md)). One shape covers both flavors:
   `head-vs-live` (pending commit against local `live`) and `head-vs-remote`
   (against `origin/live`). A gate reaches that call only for a *genuine*
   divergence: git refuses a merely **behind** ref with the same `(fetch first)`
   / `(non-fast-forward)` it gives a diverged one, so the parenthesized reason
   separates an ancestry refusal from a policy or credential one, and
   `gitlore_classify_refusal` separates the two ancestries inside it — `behind`
   (nothing of ours to publish), `diverged` (the only case with a merge to
   make), and `ahead` (the pushed ref already contains the target). Preparation
   refuses outright when the authority already contains the pending commit, and
   restores the prior HEAD if it reaches the no-`MERGE_HEAD` path: HEAD left
   detached on the authority makes the next `/gitlore:merge` take its
   already-contained early return, which hides a divergence that was never
   merged.
2. **The skill parses the directive** — the store path, the state file, and a
   verbatim continuation command — and dispatches the `gitlore:memory-merger`
   sub-agent, which the directive's own text authorizes rather than offers
   (D24). The sub-agent gets fresh context (D9), the two side diffs and the file
   tree (D44), synthesizes holistically whether or not git flagged a conflict,
   stages by explicit path in the store the state file names, and returns a
   prose summary. `No conflict.` is a valid answer.
3. **The parent reviews** the summary against the two side diffs and resumes the
   sub-agent via `SendMessage`. A rejection re-synthesizes. The user is never
   prompted: both sides of the merge already passed an approval gate, so the
   resolution is automated from their perspective (D49).
4. **The continuation** (`resolve.sh continue-after-merge`) checks the merged
   index — refusing to commit, and keeping the merge prepared, while a file the
   merge changed still holds conflict markers or the merged index itself fails
   the check, so the parent rejects with the problem lines and the sub-agent
   re-synthesizes (D52). A memory merge also composes up the tiers ahead of the
   gitlinks `OURS` records, a line both sides changed taking the tier's; a tier
   merge composes nothing, and the end of the run that follows records it
   ([take-and-compose.md](take-and-compose.md)). It runs the dangling-pointer
   report, commits under the canned merge message (D49), and moves local `live`
   onto it. Nothing is published (D86): a landing ends with
   `gitlore: merged without publishing. Run /gitlore:push to publish.` on stderr
   and exit 0. It finds the prepared merge by walking the stores rather than
   assuming memory, and refuses outright if two are prepared at once. The merge
   landed once its commit did. Every exit before the merge commit is non-zero,
   and so is one whose local move of `live` is refused after it: a divergence (a
   concurrent advance) can prepare the merge again; a silent refusal is not one.
   A message file that cannot be created, a message that cannot be built and a
   refused merge commit each print
   `… so the merge was not committed; the merge stays prepared.` after the
   failing command's own text, and a rerun once that cause is fixed lands the
   merge. A state file with no `MERGE_HEAD` (a checkout cleared it) is refused
   before anything is committed, with a line naming `/gitlore:resolve`, which
   repairs the merge state. The sub-agent and the skill route those lines, the
   merged-index and conflict-marker refusals, a `HEAD` moved mid-commit, a fresh
   `gitlore: memory merge prepared` and a post-landing
   `gitlore: pushing '…' failed, and not because of divergence` (the local
   `live` move) by name, and report any other non-zero outcome as unrecognised
   rather than landed. The last two both follow a landed merge: the fresh
   directive goes back through the loop, while the failure ends in the summary.
5. **The skill loops.** It reruns `resolve.sh`, which publishes nothing, so the
   rerun is safe whoever started the skill: each directive goes back through the
   sub-agent (a second flavor can be waiting; the script gates every tier before
   memory) until it exits 0. A rerun that exits non-zero with no directive is
   relayed, not repeated; one holding a pin line is handled as
   `pin-and-abort.md` says and skips the retry. Otherwise the skill retries the
   original commit. It tells the user which store was merged — a tier is shared
   with other repositories, the project store is not.

**The default run moves no remote ref (D86).** A memory store with a real remote
is probed after the local reports (a half-finished merge in any store, a pin
nobody holds) and before any gate: `ls-remote origin` that fails ends the run
with `gitlore: memory remote unreachable.` and exit 1. Each store the run
reaches then gets its local gate, which checks `HEAD` against local `live`,
before its remote gate, which fetches the remote's `live` and compares: a store
only ahead is reported with
`gitlore: <store> is ahead of its remote. Run /gitlore:push to publish it.`, one
only behind with a line naming `/gitlore:merge`, and a diverged one gets a
prepared merge. Tiers run before memory, so the divergence yielded is the one a
push would meet first. The run skips a tier with no remote, or a placeholder
one, before either gate and prints nothing for it. A memory store with no remote
or a placeholder one gets its local gate and then stays local: it is reported as
such, with no command, and nothing creates a remote. A remote that has never
held `live` is read off the fetch's `couldn't find remote ref` and reported as
ahead.

**Two subcommands leave a prepared merge or a lost pin without the sub-agent.**
`resolve.sh abort-merge` puts the memory root back on the commit its prepared
merge started from, and is the abort `SessionStart`'s mid-merge report names
(D81, in [merge-state-recovery.md](merge-state-recovery.md)).
`resolve.sh revert-pin <tier>` reverts the memory commit that recorded a tier at
a commit no repository holds; the default run reports such a pin before any gate
(D79, in [unresolvable-pin.md](unresolvable-pin.md)).

A crashed merge leaves a state file behind, and every gate guards on it —
classifying what survives and repairing, which may mean carrying straight on.
The state machine (marker vs full state file, `MERGE_HEAD` present, cleared by a
checkout, landed, staged, dead) is in
[merge-state-recovery.md](merge-state-recovery.md).

### The `merge` skill

Take what every store's remote holds, and publish nothing. A skill for the same
reasons `push` is: `/gitlore:merge` is the front door, but a session start line
that says `Run /gitlore:merge` has to be able to reach it from context. The body
makes one call — `gitlore-merge` — and reads the exit the same way.

For the memory root only, the take opens with the local half: a `live` that
strictly contains HEAD — commits another checkout of the store made — is checked
out detached when the store is clean, and the run says HEAD was fast-forwarded
onto its local `live`. A dirty store is reported and left where it is (exit 0),
and the remote comparison below then withholds its "already holds everything"
line, which would claim finished a store that is not; commit memory and run
`/gitlore:merge` again. A tier's local `live` ahead of its `HEAD` is checked out
by the tier take instead (D43).

Per store, an already-contained remote is nothing to do, a strictly-ahead remote
is a fast-forward, and a diverged one prepares a merge. Memory's own missing
remote is reported as nothing to take rather than a failure: a tier with no
remote is a misconfiguration worth stopping on, since it exists to be shared,
and the memory root is not. A remote that has no `live` yet is nothing to take
for either store, read off git's refusal to fetch the missing ref, so a run that
moved a tier still reaches its root write.

Stores are visited **tiers first, root last**, and root's index is written once
at the end of the run and recorded in one canned bookkeeping commit, so an
explicit take leaves the store clean (D49, D77, in
[take-and-compose.md](take-and-compose.md)). Publishing keeps tiers before
memory for a different reason: a pointer must never go out ahead of what it
points at.
