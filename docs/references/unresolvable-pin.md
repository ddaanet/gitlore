# The unresolvable pin — decisions D79, D106 and D107

A commit that a pin records and the repository that should hold it lacks: what
nothing does over it, what is reported, and why the remedies are what they are.
Read it when a `SessionStart` or `/gitlore:resolve` report names a commit that
no repository holds, or when changing a take or a compose. The take and compose
it stops are in [take-and-compose.md](take-and-compose.md); the position report
beside it is in
[session.md](session.md).

The remedy for each level and the revert are in
[unresolvable-pin-repair.md](unresolvable-pin-repair.md).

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
`revert-pin` refuses over it, giving git's message or, under Claude Code, the
file that holds it (D80, [memory-remote.md](memory-remote.md)). Both fetch
`live` only (`GITLORE_LIVE_REFSPEC`), so a commit held only on another remote
branch reads as unresolvable.

The tier pin is read from memory's *index*, as the pin guard reads it: a staged
gitlink is what the next memory commit records. Only when the index records none
the tier lacks, or one the tier's fetch brought, does `/gitlore:resolve` read
the pin a take refuses on memory's `origin/live`, then on a local `live` ahead
of `HEAD` ([unresolvable-pin-repair.md](unresolvable-pin-repair.md)), each when
the one before it found none or its fetch brought it. A lost pin in the index
yields to one an `origin/live` ahead of `HEAD` records.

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
