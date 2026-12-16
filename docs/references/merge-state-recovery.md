# Merge-state recovery — decision D81

What a gate does when it meets a merge state file it did not just write: the
marker-before-prepare discipline, and the classification of every shape a
crashed or externally-disturbed merge can leave. The merge machinery that writes
these states is in [merge-and-resolve.md](merge-and-resolve.md); this node is
what you need when a store holds a `gitlore-merge-state` you have to reason
about.

- Abort — **D81** `resolve.sh abort-merge` restores a prepared merge under git's
  `reset --merge` contract, aimed at the pending commit

*Rejected:* a hand-rolled keep, drop or refuse list for the abort.

---

A crashed merge leaves the state file behind, and every gate guards on it. The
file goes down *before* the preparation starts, not after it succeeds:
`gitlore_yield_merge` writes a marker naming the store, the flavor, both sides
and the continuation, then prepares the merge, then overwrites the marker with
the full state file. Every window inside `gitlore_prepare_merge` — a killed
`push-memory.sh`, a tool timeout — therefore leaves a file the next gate
classifies, and the marker is dropped again if the preparation refuses outright.
A marker is told from a full state file by `changed_files`, the first field the
merger sub-agent reads and the one no marker can carry; wherever a state file is
about to reach that sub-agent, `gitlore_complete_merge_state` fills a marker in
from the merge the store already holds.

**The file also carries the merged-index gate's verdict on the synthesis in
hand.** `gitlore_record_merge_index_problems` writes the check's problem lines
into `index_problems` on every run of that gate, the empty answer included, and
`gitlore_emit_merge_directive` emits them under every directive that names the
sub-agent. The gate's own lines reach only whoever ran the continuation, and a
merge kept prepared is routinely met again by a session that never saw them — a
`/clear`, a compaction, a fresh terminal — where the directive is the whole
briefing the next sub-agent gets. Recording the empty answer is what keeps a
merge held back for some other reason, a refused commit or a message that would
not build, from briefing against an objection a later synthesis already cleared.
The conflict-marker refusal also empties the field, but it exits before the gate
and so has no verdict on the synthesis it refuses: it empties the field so that
no earlier verdict is carried onto a synthesis nobody checked, and the next
continuation run checks the index and records what it finds. An empty field
after that refusal means unchecked, not clean. A file written before the field
existed reads as carrying none.

With `MERGE_HEAD` present the store sits exactly where `gitlore_prepare_merge`
leaves one, so the directive is the ordinary `continue-after-merge` and the
merge is handed back to the sub-agent:
**a prepared merge is always continued, never discarded.** By the time a gate
meets it again the sub-agent may already have synthesized and staged an answer,
and nothing in the store tells that apart from a merge no one has touched.

`MERGE_HEAD` with *no* state file is then not gitlore's at all — a `git merge`
run in the store by hand, or by an agent asked to merge one. It blocks and is
reported with the store's own status and `merge --abort` commands, never
touched: nothing there says what the merge was for, and it may hold work in
progress.

The accepted trade is a merge whose authority moved while it waited — someone
pushed to `origin/live` meanwhile. It lands against the authority it was built
on. A moved local `live` refuses the continuation's own fast-forward
(`push . <merge commit>:refs/heads/live`) as a non-fast-forward, which can
re-prepare the merge against the current authority and yield again, and a moved
remote is met by the next `/gitlore:push`, which prepares the next merge. One
extra cycle, against re-synthesizing every merge that outlives its session — and
re-preparing on sight never avoided it either, since that too merely fixed the
authority as of whenever the gate happened to run.

The continuation's move of `live` names the merge commit by its id, not `HEAD`:
`HEAD` is shared with any session using the worktree, and one that checks out
`live` before the move would make it a no-op that succeeds, with the merge on no
branch. `HEAD` is read once, right after the commit, and must have the two
parents the merge was prepared with. When it does not, `HEAD` moved inside the
commit: the run exits 1 naming `/gitlore:resolve` and keeps the state file and
the pending pin, so the default run meets the no-`MERGE_HEAD` state below, finds
the landed merge, puts `HEAD` back on it, and its head-vs-live gate moves `live`
there.

Without `MERGE_HEAD`, the guard classifies from the pinned pending commit and
the state file's own fields, and repairs. Three things produce that state, and
they leave different remains. A preparation interrupted between its checkout and
its merge leaves its marker, the pin, and HEAD on the authority, with nothing
merged. A plain `git merge --abort` run in the store drops the pointers *and*
resets the index, so nothing of the merge survives but gitlore's own files,
while `git checkout` — including the no-op re-checkout `submodule update` runs —
calls `remove_branch_state()`, which unlinks `MERGE_HEAD` and `MERGE_MSG`
silently while leaving the staged result behind (a cleanly auto-merged index has
no unmerged entry for checkout to refuse over).

- **A merge landed.** A merge commit taking the pinned pending commit as a
  parent other than its first *is* that merge, wherever HEAD sits now. Searched
  across refs **and** reflogs: a landed merge HEAD was moved off is reachable
  from no ref, and `git fsck` counts the reflogs among its roots, so "is there
  an unreachable commit" is silent on exactly this case. HEAD returns to the
  merge when doing so can lose nothing — the merge already contains HEAD and the
  tree is clean — and the commands to do it by hand are printed otherwise.
- **A merge result is staged.** The index survives the checkout that took the
  pointers, and what it holds may be a synthesis the user has already approved,
  so `MERGE_HEAD` and `MERGE_MSG` are written back and the directive asks for
  the sub-agent again — the same continuation the `MERGE_HEAD`-present case
  gets, and for the same reason: discarding the merge would take the staged tree
  with the worktree it was written into. Refused when HEAD is not the authority
  the state file names, since that commit is what the merge was built on.
- **Neither, and the file is a marker.** The preparation was interrupted before
  its merge ran. Disposed of exactly like a dead merge below, with the message
  the store's own remains support rather than an abort nobody performed.
- **Neither.** The merge is dead — the `merge --abort` shape. HEAD goes back
  onto the pending commit *before* the pin is dropped, since after a preparation
  that pin is the only reference to the divergent side; every artifact a
  preparation wrote is deleted, and the gate carries on, preparing the merge
  again if the divergence is still there.

**A landed tier merge is adopted, not only cleared.** Whether HEAD already
carries the merge or is put back onto it, the enclosing store's index still
names the commit the tier sat on before it, so `gitlore_adopt_recovered_merge`
composes the recovered tier's carrier up into the root index three-way (D78) and
stages `MEMORY.md` and the tier together. A recovery runs inside a gate and
never reaches the end of a take, so it owes the record itself. A failed up
projection stages nothing and leaves the gitlink where it is, so the tier stays
ahead of its pin for the next take to compose, which the pin guard names; one
that leaves a chunk stages the tier alone and the markers stop every pass and
commit until they are resolved. When the enclosing index already records the
tier's HEAD, the adoption is a no-op, so a re-run after a completed bookkeeping
commit does not project the carrier over root-index edits made since. The
adoption fires for a tier alone: the memory root's own recovery would otherwise
write and stage in the user's project index, outside every approval gate.
Nothing is committed here — the staged pair lands in a commit of its own when
the next approved memory commit runs, or in that commit when root holds no other
change of its own (D88).

The artifacts are deleted rather than moved aside because the next preparation
recomputes each of them from the two sides. One dead end remains: a state file
that names no pending commit, with the pin gone too, leaves nothing that can say
whether the merge landed, and the message says so.

## The deliberate abort — D81

`SessionStart`'s mid-merge report names two commands for the memory root: the
continuation that lands the prepared merge and `resolve.sh abort-merge`, which
puts the store back on the commit the merge started from. A merge with no
`MERGE_HEAD`, or a state file without its briefing, cannot land as it stands:
the report names `/gitlore:resolve`, with `abort-merge`, instead. It reads the
pending commit first, since dropping the preparation deletes the pin that names
it, and refuses, changing nothing, when the store holds no merge gitlore
prepared or no pending commit is left to return to. It detaches `HEAD` when a
branch holds it, because `reset` would carry the branch along, runs
`git reset --merge <pending>`, then drops the preparation the way a dead merge's
is dropped. The same reset serves a preparation whose `MERGE_HEAD` a checkout
unlinked, which `git merge --abort` alone cannot restore.

**D81 — Abort restores under git's `reset --merge` contract**

`git reset --merge` is what `git merge --abort` runs, and what it keeps, drops
or refuses over uncommitted work is git's contract (git-reset(1)), which this
design does not restate. The directive text defers to it as well. The abort is
aimed at the pending commit instead of the commit the merge began on, so one
command covers both the `MERGE_HEAD`-present and the checkout-cleared shape.

## Rejected alternatives

**A hand-rolled keep, drop or refuse list for the merger's work.** A list of
which uncommitted files an abort keeps, drops or refuses over is a restatement
of `reset --merge`, and it did not close: three review rounds each found a case
the list missed, because the cases are git's index states, not a set this design
enumerates (D81).
