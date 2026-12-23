# The unresolvable pin — decisions D79, D106 and D107

A commit that a pin records and the repository that should hold it lacks: what
nothing does over it, what is reported, and the remedy each level has. Read it
when a `SessionStart` or `/gitlore:resolve` report names a commit that no
repository holds, or when changing a take, a compose or the revert. The take and
compose it stops are in [take-and-compose.md](take-and-compose.md); the position
report beside it is in
[session.md](session.md).

- The pin — **D79** an unresolvable pin, a recorded commit its repository lacks,
  is an integrity error at every level: nothing composes over it and nothing is
  recorded under it, and the memory commit yields where the take would refuse
  for uncommitted changes (D50); a tier gitlink is published by the checkout
  that recorded it or reverted whole by `/gitlore:resolve`, and the parent's pin
  on memory has no command
- Covered states — **D106** a remedy covers only the states gitlore's own flows
  leave; a state outside them is named by a checkable condition, and meeting it
  draws a refusal naming the condition and one plain git command back to a
  covered state, never a special-cased remedy of its own
- The revert — **D107** `revert-pin`'s revert is a three-way merge whose index
  files merge entry-wise, keyed on each bullet's path, as every merge of an
  index does; it commits only when no file is left in conflict, and abandons the
  revert otherwise

*Rejected:* a fallback base for the compose · a reset of memory's `live` past
the commit that recorded a lost pin · reverting only the gitlink line · a
command or a url change for the parent's pin · a healthy report over an
unresolvable pin · preserving every staged state across the repair · a dedicated
line-removal pass over `MEMORY.md` for the revert.

---

## Mechanism

### What counts

Two pins can name a commit the module lacks: memory's gitlink on a tier, and the
parent's pin on memory. A pin is unresolvable only when the module's checkout
lacks the commit *and* one fetch of the module's `live` did not bring it, so a
commit only the remote holds is a take's business, not an integrity error.
`SessionStart` makes that fetch read-only while it reports; `/gitlore:resolve`
fetches before it decides (`gitlore_resolve_check_pins`). A failed fetch cannot
tell an unfetched commit from a lost one, so `SessionStart` reports nothing for
it. `/gitlore:resolve` reports a failed tier fetch as such, with no revert
command, and exits 1; `revert-pin` refuses over it. A failed fetch of memory's
`live` withholds the parent-pin verdict and the verdict on a tier pin only
`origin/live` records, so the reachability probe reports memory's remote;
`revert-pin` refuses over it, printing git's message. Both fetch `live` only
(`GITLORE_LIVE_REFSPEC`), so a commit held only on another remote branch reads
as unresolvable.

The tier pin is read from memory's *index*, as the pin guard reads it: a staged
gitlink is what the next memory commit records. Only when the index records none
the tier lacks, or one the tier's fetch brought, does `/gitlore:resolve` read
the pin a take refuses on memory's `origin/live`, then on a local `live` ahead
of `HEAD` (below), each when the one before it found none or its fetch brought
it. A lost pin in the index yields to one an `origin/live` ahead of `HEAD`
records.

### What it stops

A recorded commit the module lacks is never a base. The compose refuses a tier
whose base commit the tier does not hold, and composes nothing over it. A take
refuses a root merge, fast-forward or catch-up of `HEAD` onto a local `live`
ahead of it, onto a commit recording such a gitlink, after taking the tiers,
with memory neither moved nor composed; the message names the commit, the tier
and the remote that lacks it. No compose reads a fallback base. The pending
report and the dangling report hold back for the lost tier: the dangling lines
under it are not stale, since their files are in the lost commit, and telling
anyone to delete them would be wrong. No commit records a module below such a
pin at another commit, so the pin never moves backward silently.

### The report

`SessionStart` and `/gitlore:resolve` name the commit and the remote that lacks
it, plus the repo `.gitmodules` names when that is a different repo from the
module's remote. "A different repo" is not a string comparison: by D64
`.gitmodules` records https for a GitHub repo while the module's own remote can
stay on ssh, so the two urls are compared in https form with userinfo dropped
(D80). A placeholder `.gitmodules` url draws no such clause, whatever the
module's remote, because the placeholder names no repository. A store with no
usable remote, whether no origin or the placeholder url, says local, and there
is no second repo to name. `/gitlore:resolve` does not say "healthy" over it; it
checks before the gates, so no push publishes past it, and exits 1.

The urls are text the user's config or a contributor's PR chose. The user's line
shows them under D80; the agent's line says the user has them.

The remedy is per level.

- **A tier gitlink.** The checkout that recorded it runs `/gitlore:push`, which
  publishes the tier commit; the next `/gitlore:merge` then retries. When that
  checkout no longer exists and this checkout's memory index records the pin,
  `/gitlore:resolve` prints the revert command, `resolve.sh revert-pin <tier>`.
  A pin memory's remote records ahead of `HEAD`, which a take refuses whether or
  not `HEAD` records it too, is read the way the take reads it:
  `/gitlore:resolve` and `revert-pin` fetch memory's `live` and read
  `origin/live:<tier>` when memory's `HEAD` and `live` sit under it. The report
  prints the fast-forward of memory's `live` and `HEAD` to `origin/live` as a
  verbatim command, then the revert. A pin recorded only on memory's local
  `live` ahead of `HEAD`, which another checkout of the store committed and the
  root's catch-up refuses (D59), is read from `live:<tier>` when `HEAD` sits
  strictly under `live`, after the index and `origin/live` found none; the
  report prints `checkout --detach live`, then the revert. A pin the index
  records and such a `live` records too gets the same report and sequence, since
  the revert refuses off `live` and the catch-up onto it. Over memory's
  uncommitted or staged changes either sequence opens by setting them aside with
  `stash push -u -m <tag>`, the tag unique to the report, and closes by
  restoring the entry carrying that tag, run whether or not the steps before it
  went through, so a push that saved nothing (it can fail, as over an
  intent-to-add file) restores nothing and never takes another stash. The
  restore tries `stash pop --index`, which brings staged edits back staged and
  drops the entry, then `stash apply` of the same entry, since git refuses the
  first whole, with nothing restored, when a staged edit does not apply to what
  the repair brought. The apply brings back the worktree's version of every
  file, with conflict markers where the two sides collide; edits both sides made
  alike, or far enough apart, merge without one. What was staged, a tier's
  gitlink included, can come back unstaged, and a staged version that differs
  from the worktree's does not come back at all. So the apply never drops the
  entry, even when it goes through: the entry holds everything as it was set
  aside, the staged version at `<entry>^2` and untracked files at `<entry>^3`,
  which exists only when there were some. When `pop --index` applies the staged
  half and conflicts in the worktree instead, the conflicted file and the
  untracked files are already back, and the apply refuses over the unmerged
  index (`needs merge`) and changes nothing. An untracked file the repair also
  brought stays the repair's (`already exists`), and the set-aside version is
  only in the entry. The entry is a snapshot from before the repair, so it also
  differs from memory by what the repair did: where `HEAD` recorded the lost
  pin, it still holds the lost gitlink and the lost index line. Only the user's
  own changes in it are brought back, and those are its differences from its
  base: `<entry>^1` to `<entry>^2` for what was staged, `<entry>^1` to `<entry>`
  for tracked files in the worktree, and all of `<entry>^3` for untracked files.
  A line ahead of the commands states that rule, names the entry by its tag, and
  gives the acts in order: resolve the markers and `git add` those files, since
  the next set-aside and checkout refuse over an unmerged index; merge each of
  those changes that is missing into memory as it is now, copying no file or
  gitlink over because it differs, and restage what came back unstaged; then run
  the command that drops it. That command finds the entry by its tag too, and
  fails, dropping nothing, when no entry carries it. Another tier's staged
  gitlink yields to the commit the sequence brings `HEAD` to: when that commit
  records the tier at another gitlink than `HEAD` does, the first command
  unstages the staged one, nothing restores it, and a line ahead of the commands
  names the tier and says `/gitlore:merge` takes its latest. Any other staged
  gitlink is set aside and restored: the stash carries it, and an uncommitted
  `/gitlore:add-tier` mount with its `.gitmodules` entry, while the tier
  worktrees stay where they are; a mounted tier set aside this way is an
  untracked nested repository until the restore, which `revert-pin` does not
  count as a change. Where other tiers' staged gitlinks are the only change, the
  stash would save nothing, so the sequence unstages them with `reset` and
  restages each one it carries at its commit with `update-index --cacheinfo`.
  Every path in the printed commands is `%q`-quoted. The printed commands target
  bash; fish is unsupported. No command is run for the user, and `revert-pin`
  over the remote state refuses with the same fast-forward rather than saying
  there is nothing to revert; over the local `live` state it refuses with the
  checkout and its own command again, inside the set-aside and restore over
  memory's changes, not with `/gitlore:merge`, whose catch-up refuses that pin.

  When memory's index stages the lost tier's own gitlink at another commit than
  its `HEAD` records, an added or removed one included (`:<tier>` against
  `HEAD:<tier>`), `/gitlore:resolve` reports that lost pin with no sequence and
  `revert-pin` refuses ahead of every check but the checkout and mid-merge ones:
  each names the tier, offers `/gitlore:commit` for a staged change that is
  wanted or `git -C <memory> reset -q -- <tier>` to drop it, then
  `/gitlore:resolve` again, and changes nothing (D106). Where `origin/live` or a
  local `live` ahead of `HEAD` records the pin, a commit would fork `HEAD` from
  it, past any printed repair, so only the drop is offered. The check is per
  tier: of two lost pins, one staged, the other still gets its sequence.
- **The parent's pin on memory.** The report says the memory holding it has not
  been merged upstream, with no command and no url change. A contributor's pull
  request carrying only the pin is out of reach until their memory is merged;
  one carrying the url too is reachable once `git submodule sync` moves origin
  to their repo, and accepting that url, like whether the parent push refuses to
  publish such a pin, belongs to the multi-repo design.

The commit's pin refusal names `/gitlore:merge` for a pin the tier does not
hold, and prints no `checkout --detach <pin>` for a pin it cannot check out.

### The revert

`resolve.sh revert-pin <tier>` reverts, on memory's `live`, the commit that
recorded the tier at the lost commit. It is a revert and never a reset, so the
commit stays in history and the root lines it carried go with it. A holder found
alive afterwards sits ahead of the reverted pin, and the compose re-adopts its
lines. It refuses, saying why and changing nothing, when

- the tier is not checked out, or a store is mid-merge, or memory's index stages
  that tier at a gitlink its `HEAD` does not record (above), or memory has
  uncommitted changes, another tier's staged gitlink included (a tier's worktree
  is excepted, since the lost tier is off the recorded commit by definition and
  a revert writes no tier's worktree, and so is an untracked nested repository);
  the uncommitted-changes refusal prints the set-aside, the checkout of `live`
  when `HEAD` is behind a `live` that records the lost pin, the revert and the
  restore, the same commands the report prints, since a memory commit yields
  where the take would refuse for uncommitted changes (D50) and so cannot clean
  the tree, and says the restore runs whether or not the lines before it went
  through;
- memory's `HEAD` is not on its `live` (when `HEAD` is behind a `live` that
  records the lost pin, with the checkout of `live` and the revert to run);
- `live` records no commit for the tier, the tier holds the commit after a fetch
  (then `/gitlore:merge` is the remedy), the fetch of the tier's remote failed
  (a remote with no `live` yet is not a failure), or no commit on `live` records
  the tier at it;
- the recording commit is a merge commit, which is reverted by hand with
  `git revert -m 1`;
- the revert leaves a file in conflict, in which case it is abandoned and memory
  is as it was, and the message names the files still in conflict and says a
  revert that needs a conflict resolved by hand is beyond `revert-pin`.

The revert runs as git's line-wise `revert --no-commit`, base the recording
commit, ours `HEAD`, theirs the recording commit's parent. Then
`gitlore_merge_indexes` (`scripts/lib/index-merge.sh`) redoes every index those
three commits carry entry-wise over git's result, the cleanly merged ones too,
so the lost commit's index lines go while a line a later commit added beside
them stays, and a path the line-wise revert would re-add where a later commit
already added it lands once. With nothing left in conflict, `revert --continue`
commits it with git's default revert message.

On success the local `live` advances and the message lists every path the
reverted commit changed, the revert undoing them all, with the command that
shows the full diff. Publishing the revert is `/gitlore:push`'s.

## Decisions — D79, D106, D107

**D79 — An unresolvable pin is an integrity error at every level**

A recorded commit that the repository which should hold it lacks composes
nothing and has nothing recorded under it. The memory commit yields where the
take would refuse for uncommitted changes (D50): it records root's own changes
over the unchanged lost gitlink, and records nothing under it. Two ways to get
there exist for a tier gitlink: `gitlore_push_stores` pushes every tier before
memory and stops on a tier failure, so only `--no-verify` or a raw push in
memory records a tier commit its remote never received; and a tier remote that
lost the commit. The parent's pin is reached by a pull request that carries a
pin its memory has not published.

My human partner's calls. The take still takes the tiers, then refuses the root
merge without moving or composing anything, and the compose takes no fallback
base. For a holder that no longer exists `/gitlore:resolve` reverts the *whole*
memory commit on `live`, never a reset, so the root lines the lost tier commit
carried go with it; the whole commit still goes when it carries fact edits or
other tiers' gitlinks too, and the success message lists every path the revert
changed, the full diff staying reachable from the reflog. One rule covers the
parent's pin on memory, with the remedy differing by level because only the tier
gitlink has a checkout that can publish it.

**D106 — A remedy covers only the states gitlore's own flows leave**

A printed remedy is a sequence over a state, and every state outside the ones
gitlore's flows leave needs its own branch, each with a failure mode the common
path never meets. So a remedy covers the common states, and an uncommon one is
named by a condition a script can check; meeting it draws a refusal that names
the condition and one plain git command back to a covered state, never a
special-cased remedy of its own. My human partner's call: support the common
states, failsafe on the uncommon ones rather than piling up esoteric cases.

The staged tier gitlink is the instance, and whose it is decides. Another tier's
is common: a take over uncommitted memory leaves the moves it takes staged until
the next memory commit (D88), and `/gitlore:add-tier` over pending work leaves
its mount staged. So the remedies carry it across the repair, in the tagged
stash, or by an unstage and a restage when it is staged alone, which `git stash`
cannot save, unless the commit the repair brings `HEAD` to records that tier at
another gitlink than `HEAD` does. There the incoming record wins and the staged
move is dropped: putting it back would move the pin backward, or conflict in the
stash's restore. Which of the two is newer is not compared, since
`/gitlore:merge` takes the tier's latest again. The lost tier's own is refused:
a restage puts back whatever was staged, so where that is the lost pin the next
`/gitlore:resolve` reports it again and `revert-pin` sets it aside, finds
nothing to revert and restores it, a loop. The condition is `:<tier>` differing
from `HEAD:<tier>` for the lost tier; the way back is a `reset` of the tier
path, or `/gitlore:commit` unless a `live` ahead of `HEAD` records the pin.

**D107 — The revert merges indexes entry-wise**

A revert of the recording commit is a three-way merge, and an index is a list of
entries keyed by path, not prose (`scripts/lib/index-merge.sh`). Line-wise, the
lost commit's index line conflicts with any line a later commit added next to
it, which is the common case since new lines go at the end, and every retry
fails the same way; and a clean line-wise revert can re-add a path a later
commit added at another offset, the duplicate pointer the compose check refuses.
Under the presence rule the lost line, present at base and missing from theirs,
goes, and a later line, added since base on ours, stays. A conflict that
survives the entry-wise merge, in an index or any other file, is a disagreement
only a reader can settle, so the revert is abandoned rather than committed with
markers or left half-done.

## Rejected alternatives

**A fallback base for the compose.** An empty or nearest-ancestor base would
read every line root dropped as one the tier added, or merge against a carrier
root never saw. The compose composes nothing instead (D79).

**Resetting memory's `live` past the recording commit.** It rewrites history the
other checkouts hold and drops the commit's fact edits silently. A revert keeps
the commit in history and lists what it undid (D79).

**Reverting only the gitlink line.** The root lines the lost tier commit carried
would stay in root, describing files no repository holds (D79).

**A command or a url change for the parent's pin.** Whether to accept another
repo's url belongs to the multi-repo design, and no command here makes a commit
exist that its memory has not published (D79).

**Reporting a healthy state over the pin.** The state is an integrity error: a
`/gitlore:resolve` that publishes or merges past it spreads the dangling record
(D79).

**A dedicated line-removal pass over `MEMORY.md` for the revert.** It would be a
second mechanism beside the entry-wise merge, with rules of its own for a line a
later commit reworded or re-added; the merge every other index merge uses
already settles both by the presence rule (D107).

**Preserving every staged state across the repair.** Each state `git stash`
cannot carry needs its own set-aside and restore, and restoring a staged lost
pin re-creates the state the repair exists to remove. A refusal with one command
back to a covered state ends the class (D106).
