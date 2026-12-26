# Repairing an unresolvable pin

The remedy each level has for the pin [unresolvable-pin.md](unresolvable-pin.md)
reports, and the revert. Read it when changing a printed repair or `revert-pin`.

## The remedy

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
  the revert refuses off `live` and the catch-up onto it. When the fetch of
  memory's `live` fails, `/gitlore:resolve` still reports a lost pin the index
  or local `live` records, but prints no command or set-aside, which would end
  in a `revert-pin` that refuses: it gives git's message (under Claude Code, the
  file holding it: D80, [memory-remote.md](memory-remote.md)) and says to make
  memory's remote reachable and run it again. The refusal over a staged gitlink
  (below) stands, since its commands work offline. Over memory's uncommitted or
  staged changes either sequence opens by setting them aside with
  `stash push -u -m <tag>`, the tag unique to the report, and closes by
  restoring the entry carrying that tag, run whether or not the steps before it
  went through. The restore line is `resolve.sh restore-aside <tag>`
  (`gitlore_restore_aside`): it takes the entry whose message is that tag, so
  after a push that saved nothing (it can fail, as over an intent-to-add file)
  it restores nothing, says so and exits 0, and it never takes another stash. It
  tries `stash pop --index`, which brings staged edits back staged and drops the
  entry, then `stash apply` of the same entry, since git refuses the first
  whole, with no tracked change restored, when a staged edit does not apply to
  what the repair brought. The apply brings back the worktree's version of every
  file, with conflict markers where the two sides collide; edits both sides made
  alike, or far enough apart, merge without one. What was staged, a tier's
  gitlink included, can come back unstaged, and a staged version that differs
  from the worktree's does not come back at all. So the apply never drops the
  entry, even when it goes through. When `pop --index` applies the staged half
  and conflicts in the worktree instead, the conflicted file and the untracked
  files are already back, and the apply refuses over the unmerged index
  (`needs merge`) and changes nothing. An untracked file the repair also brought
  stays the repair's (`already exists`), and the set-aside version is only in
  the entry.

  Over a kept entry `restore-aside` exits 1 and prints what is left to do, and
  nothing is printed about a kept entry before one exists. git's output from
  both calls is held, since its hints contradict those steps, and reaches the
  report as D80 places it ([memory-remote.md](memory-remote.md)). A lock error
  that outlasts the retries, from either call, is not a conflict: the report
  says the changes are still set aside under the tag and to run the same command
  again. git refuses a stash over an unmerged index in the same words
  (`could not write index`), so over one neither call is retried or read as a
  lock. The entry is a snapshot from before the repair, so it also differs from
  memory by what the repair did: where `HEAD` recorded the lost pin, it still
  holds the lost gitlink and the lost index line. Only the user's own changes in
  it are to be brought back, and those are its differences from its base:
  `<entry>^1` to `<entry>^2` for what was staged, `<entry>^1` to `<entry>` for
  tracked files in the worktree, and all of `<entry>^3` for untracked files,
  which exists only when there were some. The command compares each of those
  paths with memory and lists only the ones that are not back exactly as set
  aside, with the `diff` or `show` that reads the change, then the unmerged
  paths with one `add` that settles them, a deleted one included (never an `rm`,
  which would take a tier's worktree), since the next set-aside and checkout
  refuse over an unmerged index, then the drop. The reads name the entry by its
  commit, which a later stash does not renumber; the drop finds it by its tag,
  and fails, dropping nothing, when no entry carries it. Another tier's staged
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

  A take refused for uncommitted changes, in memory or in a tier, asks for a
  memory commit and another take, except while `origin/live` or a local `live`
  ahead of `HEAD` records a lost pin: the commit would fork `HEAD` from it, past
  any printed repair. There the take says to commit nothing and names
  `/gitlore:resolve` (`gitlore_lost_pin_advice`), whose sequence sets the
  changes aside and restores them; the next take then asks for the commit where
  it still needs one. The dirty-tier refusal comes before the take's own fetch
  of memory, so it fetches memory's `live` first. A pin whose tier fetch failed
  counts as lost here, since the commit forks all the same and
  `/gitlore:resolve` names the remote to make reachable.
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
lines.

The recording commit is the oldest one that sets the gitlink to the lost commit
since the last commit on `live` that records the tier at a commit it holds. When
several memory commits in a row record lost commits, each run reverts one,
newest pin first, and leaves the tier at the pin before it, which the next
`/gitlore:resolve` reports in turn; the commit that reverted a later pin also
sets the gitlink to the earlier one, and is not the recording commit. The last
run leaves the tier at a commit it holds.

`revert-pin` refuses, saying why and changing nothing, when

- the tier is not checked out, or a store is mid-merge, or memory's index stages
  that tier at a gitlink its `HEAD` does not record (above);
- the fetch of memory's `live` fails, giving git's message or the file that
  holds it (a store with no remote, or a remote with no `live` yet, is not a
  failure); this comes ahead of every refusal below, so none prints commands
  that end in a refused `revert-pin`;
- memory has uncommitted changes, another tier's staged gitlink included (a
  tier's worktree is excepted, since the lost tier is off the recorded commit by
  definition and a revert writes no tier's worktree, and so is an untracked
  nested repository); the uncommitted-changes refusal prints the set-aside, the
  fast-forward to an `origin/live` ahead that records a lost pin or the checkout
  of `live` when `HEAD` is behind a `live` that records the lost pin, the revert
  and the restore, the same commands the report prints, since a memory commit
  yields where the take would refuse for uncommitted changes (D50) and so cannot
  clean the tree, and says the restore runs whether or not the lines before it
  went through;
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
shows the full diff. It names the next step: `/gitlore:push`, which publishes
the revert, or `/gitlore:resolve` again while the tier's pin is still lost.
