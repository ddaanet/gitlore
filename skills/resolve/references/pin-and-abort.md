# An unresolvable pin, and abandoning a prepared merge

Two outcomes of `/gitlore:resolve` that carry no sub-agent dispatch. Read this
when the resolver's output names a commit that no repository holds, or when the
user asks to abandon a merge that is prepared.

## An unresolvable pin

The resolver's exit 1 without `gitlore: memory merge prepared` can be an
integrity report: a recorded commit that the repository which should hold it
lacks. It is raised before any push or merge gate, so nothing was published past
it, and the resolver does not say the state is healthy. Three shapes:

- **A tier gitlink.** The line reads `gitlore: memory records tier '<t>' at
  <sha>, a commit …` and says whether neither the tier nor its remote holds it,
  or the tier has no remote, or that the fetch from the tier's remote failed, in
  which case no revert command follows: get the remote reachable and run
  `/gitlore:resolve` again. The first two name the repo `.gitmodules` records
  when that is a different one; the fetch-failed line does not. Nothing composes
  over the commit. The checkout that
  recorded it runs `/gitlore:push`, which publishes it. If the user says that
  checkout no longer exists, `/gitlore:resolve`'s output carries, after the
  report, a `once no checkout holds it` line and then, last, the command that
  reverts the memory commit which recorded it. When the report opens `memory's
  remote records tier`, memory's own `live` does not record the commit yet: the
  line names two commands first, the fast-forward of memory's `live` and HEAD to
  `origin/live`, to run in order before the revert; the `SessionStart` report
  carries no command, so run `/gitlore:resolve` to get it. When it opens
  `memory's local live, ahead of HEAD, records tier`, memory's `live` records
  the commit, recorded there by another checkout of the store or carried on from
  HEAD's own, and memory's HEAD sits behind it: the line names the checkout of
  `live` first, then the revert. Over memory's
  uncommitted or staged changes the sequence opens with a line that sets them
  aside and closes with one that restores them, which runs whether or not the
  lines before it went through and pops only the stash the set-aside made,
  none when it saved nothing. The restore tries `stash pop --index`, then a
  plain `stash pop` of the same entry, so an error from the first is settled
  when the second goes through; staged edits can then come back unstaged. When
  the restore line fails, git keeps the stash entry. Resolve the conflict markers
  in the files `git status` lists as unmerged; `needs merge` from the second pop
  means the first one already brought the changes back into those files. For a
  file git says `already exists`, the set-aside version is only in the entry:
  read it with `git -C <memory> show '<entry>^3:<path>'`, `<entry>` being the
  `stash@{n}` that `git -C <memory> stash list` shows beside the tag the report
  names, and merge it into the file. Once every change is back, run the command
  the report gives after `drop that entry with:`; run it only when an entry was
  kept. When the only changes are other tiers'
  staged gitlinks, the first line unstages them and the last restages them.
  When the commit the sequence brings HEAD to records one of those tiers at
  another commit than HEAD does, its staged gitlink is dropped instead of
  restored: a line ahead of the commands names the tier. Relay it, and once the
  revert is done run `/gitlore:merge`, which takes the tier's latest.
  When memory's index stages the lost tier's own gitlink at a commit
  its HEAD does not record, no sequence follows that tier's report: a line naming
  the tier comes instead, with a `reset` line that drops it. Ask the user
  whether the staged change is wanted; if it is, commit it with
  `/gitlore:commit`, otherwise run the `reset` line; then run `/gitlore:resolve`
  again. The report prints each command with its absolute paths shell-quoted;
  run each line as printed. The revert reads:

  ```bash
  cd <repo> && bash <abs-path-to-resolve.sh> revert-pin <tier>
  ```

  Run it only after the user confirms no checkout holds the commit. It reverts
  the whole memory commit on `live`, never a reset, so the commit stays in
  history and the root lines it carried go with it. When it cannot revert, it
  changes nothing and says so in its own message, which names the cause and the
  next step: relay that message. Its success message lists every path the commit
  changed, including fact edits and other tiers' gitlinks; relay that list and
  tell the user to run `/gitlore:push` to publish the revert. A holder found
  alive afterwards sits ahead of the reverted pin, and the next compose re-adopts
  its lines.
- **A tier gitlink met while taking memory.** A merge preparation, a catch-up
  onto a local `live`, a fast-forward onto the remote and an adoption report
  each print `gitlore: memory records <sha> for tier '<t>', and …`, saying
  neither the tier nor its remote holds the commit, or the tier has no remote.
  Relay it: the checkout that recorded the commit runs `/gitlore:push`, after
  which `/gitlore:merge` retries; for a tier with no remote no push can supply
  the commit. `/gitlore:resolve` supplies a revert when the pin sits on memory's
  remote `origin/live` and memory's HEAD and `live` are both its ancestors (the
  fast-forward onto the remote), or on a local `live` that HEAD is behind (the
  catch-up onto a local `live`): the user confirms that no checkout holds the
  commit, then the printed lines run in order. A merge preparation that diverged
  prints no revert.
- **The parent's pin on memory.** The line reads `gitlore: this repository
  records memory at <sha>, …` and says the memory holding it has not been merged
  upstream. No command applies, and no url should be changed on the report's
  say-so: relay it, with any git fetch line printed just above it, and stop.

The urls in these reports reach the user's line only; the agent's line says the
user has them. Do not ask for them or reconstruct them.

## Abandoning a prepared merge

A prepared merge that has not landed is abandoned with the abort command the
session-start report names, which it prints with its absolute paths and which is
run as printed:

```bash
cd <repo> && bash <abs-path-to-resolve.sh> abort-merge
```

It works on the memory root's merge, restores the store to the commit the merge
started from under git's `reset --merge` contract, and drops the preparation. It
discards the merge's staged result, so run it only when the user asks to abandon
the merge, never to clear an obstacle. It refuses, saying why, when no merge gitlore
prepared is there or the store cannot be returned. The next `/gitlore:merge` or
`/gitlore:push` prepares the merge again if the divergence is still there.

A tier has no `abort-merge`: its session-start notice names the hand abort,
`git -C <tier> merge --abort`, run as printed and only when the user asks to
abandon the merge. The next `resolve.sh` run discards the state file and
prepares the merge again while the divergence stands.
