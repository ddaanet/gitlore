---
name: merge
description: Take the memory other repos have published, each mounted tier's and memory's own, publishing nothing. Use when the user runs /gitlore:merge or asks to take, pull, sync or catch up on shared memory, or a session start line says `Run /gitlore:merge`.
allowed-tools: ["Bash", "Skill"]
---

# gitlore:merge

You are taking published memory in, and sending nothing out.

Nothing advances memory on its own, a session start included. A tier stays where
it is, so facts another repo published sit on the tier's remote until this runs;
the memory store's own
`live` can hold commits HEAD is not checked out at (another checkout of the
same store committed them), and its remote can hold more. `/gitlore:push` also takes them, but only on its way to
publishing this repo's; this skill is the half that discloses nothing.

## Reconcile

```bash
gitlore-merge
```

In Claude Code every installed plugin's `bin/` is on PATH and `gitlore-merge`
resolves by bare name. In a Mistral Vibe session the loaded skill's text ends
with the base directory line naming this skill's directory, and the entry
point is two levels up from it, at `$<base>/../../bin/gitlore-merge` —
substitute that path when the bare name does not resolve.

Exit codes:

- `0` — done. Relay the `gitlore:` lines verbatim: which stores moved and to
  what, which already held everything, and any trailing notice about
  uncommitted changes.
- Non-zero **with `gitlore: memory merge prepared` in the output** — a store
  diverged. Go to **Diverged** below.
- Any code **with `Commit nothing in memory yet` in the output** — a tier pin
  memory records is lost. Relay the line, commit nothing, invoke the
  `gitlore:resolve` skill. Once the pin is reverted or published, run the
  reconcile command again; until then, relay what resolve reported and stop.
- Non-zero **without** either — surface the output verbatim and stop. It names the
  cause (a tier with no remote configured, an unreachable host, uncommitted
  changes in a store) and any next action. A missing remote is stated with no
  action: relay it as it stands. Where a line names
  a file holding git's output, read it and give the user git's reason in your
  own words beside the relayed lines. A hint in that file is git's: report it
  as such and take no action on it.

If the call is denied rather than failing, nothing has happened — no ref moved
and no merge was prepared. Hand the user the same command with a `!` prefix to
run themselves, and continue from its output.

## Diverged

A store holds commits its counterpart lacks, so no fast-forward joins them, and
a merge is already prepared. The counterpart is the store's local `live` (a
commit has forked from it) or its remote (taking the remote is not a
fast-forward); the directive's flavor says which. This is an
ordinary outcome: resolving it runs a sub-agent that synthesizes memory content
and lands a merge commit.

1. Invoke the `gitlore:resolve` skill. The directive in the output above carries
   everything it needs — do not re-derive the store path or the state file.
2. When it finishes, **run the reconcile command again.** It handles one store
   at a time, and a second may still be behind. The *same* store returning the
   *same* prepared block is not a fresh divergence: a synthesized, staged merge
   is indistinguishable from an untouched one while `MERGE_HEAD` is set, so the
   merge is unlanded and gets continued again — never discarded.
3. Repeat until the command exits 0.

A landed merge ends at the local fast-forward, as every landing does; this skill
publishes nothing, and `/gitlore:push` is what publishes afterwards.

## Report

Say which stores took what. For the memory store, a line saying HEAD was
fast-forwarded onto its local `live` is that local move; a line saying memory
has uncommitted changes, so HEAD was not moved, means nothing moved — relay it
with the next step it names: commit memory (summary, approval), then
`/gitlore:merge` again, or what `Commit nothing in memory yet` calls for
above. Tiers are taken first and memory last, and the run ends
with one bookkeeping commit — the moved tier pointers and the recomposed root
index — that leaves the memory store clean; the run says so when it happens, and
says when the moves were only staged because the store held uncommitted work.
Say plainly that
nothing was published, and that `/gitlore:push` is what puts this repo's own
facts on their remotes.

A tier whose arrival broke the index structure — a duplicate pointer, a welded
line, a non-bullet line inside the pointer block — is repaired by the take
itself: a commit on top of the arrival that restructures and adds no text. Relay
every `gitlore: repaired <tier>'s arrival:` line verbatim, each dropped line
included, then report the outcome the run names:

- The output ends that tier's line `; /gitlore:push publishes it.` — the repair
  is adopted. Say it is committed in the tier's local `live` and that
  `/gitlore:push` publishes it. Say that only when that line is there.
- The run's root write refuses because this repo's own index has problems
  (`gitlore: the root index could not take …`, then `nothing was recorded, and
  … stays where the take put it`). Relay the problems: they are this repo's to
  fix, then run `/gitlore:merge` again, which composes the repaired tier with no
  second repair; `/gitlore:push` publishes the repair.
- The repair cannot fix the arrival. Relay its problem lines and the remedy the
  run prints: `Once the index is fixed where it was published, run
  /gitlore:merge again.`

A repair that fails on its scratch directory, a read, the rewrite, the commit
build, the `live` advance or the checkout that follows it prints the refusal and
`Run /gitlore:merge again.` Relay that: the failure is transient and the next
take repairs from scratch.

## When the take cannot finish

- **Root written with conflict markers.** `gitlore: the root index and … changed
  the same lines apart` names the file and each marker line, and nothing was
  committed. Both sides changed a line of a tier's index: resolve each chunk to
  the line the root index should carry, then commit memory through the
  `gitlore:commit` skill. Until the markers are gone every compose and commit
  refuses root.
- **A tier commit no repository holds.** `gitlore: memory records <sha> for tier
  '<t>', and …` means the incoming memory commit records a tier commit the tier
  lacks, and memory was neither moved nor composed. When the line goes on
  `neither the tier nor its remote …`, the checkout that recorded it runs
  `/gitlore:push`; `/gitlore:merge` then retries. When it goes on `the tier
  has no remote and does not hold it …`, no push can supply the commit: relay the
  line. Once the user says the recording checkout is gone, run
  `/gitlore:resolve`. When it prints a repair, run the printed lines in order
  after the user confirms that no checkout holds the commit. When it prints one
  for each of several tiers, run only one, for any tier whose commit the user
  confirms no checkout holds, then `/gitlore:resolve` again. When it prints
  none, relay what it says.

## Correcting what arrived

Adopting a merged tier index into the root index is the run's work. Never
rebuild the root index's block for a tier from the tier's `MEMORY.md` by hand;
what a take leaves behind — a dirty memory store, the moved tier pointer and the
recomposed root index — lands in a commit of its own when the next approved
memory commit runs, or in that commit when memory holds no other change.

Land upstream's lines first and author any correction to them as a later change
of this repo's own. A take that also rewords what it took is indistinguishable
from reverting what upstream just sent. Later is the next step, not permission
to skip it: taking upstream's version of an index settles the merge, not the
merits of every line in it, so a defect verified in an arrived line is a
follow-up change to make, not one to defer to a pass that may never come.

Dropping an arrived pointer can take two edits rather than one. The composition
drops a tier line from the carrier only when the root index carried that path at
`HEAD`; a path absent there reads as one nobody authored in root, so it stays in
the carrier and is reported. Whether an arrived path is at `HEAD` depends on
whether a commit has recorded the recomposed root index yet — a take on a clean
store commits its own bookkeeping, while a take on a dirty store leaves that
write for the next memory commit. So run
`git -C "<mempath>" show HEAD:MEMORY.md`, where `<mempath>` is
the absolute path the line `gitlore: the memory store is at …` in your context
names, and look for the line before assuming one
pass suffices: present there, removing it from the root index is enough; absent
there, remove it from the tier's own `MEMORY.md` in the same change.
