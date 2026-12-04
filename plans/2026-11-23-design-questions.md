# Design questions

Held for a design pass, not dispatchable as they stand. The rest is in
`TODO.md`.

## Cross-repo parent-merge story

Design the cross-repo parent-merge story separately, on my human partner's
model: memory is a ratchet on live with a timeline apart from the code, so
copying or merging a parent branch ignores memory, and memory changes are
reviewed and merged separately. Their typical case: a contributor clones the
memory repos and submits a PR whose memory pin points at their own memory repo,
with a module URL pointing at it too.

Plain git 2.47, probed in /tmp/claude/q3-url-probe2/run.sh: a PR with the pin
only pulls fine, then `git submodule update` fails with not our ref and a fresh
recursive clone exits 128, until their memory is merged upstream; a PR with pin
and URL pulls fine, `git submodule update` fails until `git submodule sync`,
which moves memory's origin to their repo, and a fresh clone succeeds with
origin on their repo, so /gitlore:push would publish there (read, not run; tier
variant not run).

Earlier probes: a branch checkout leaves memory's checkout alone and
`git add -A` then records local memory HEAD; a merge where only their side moved
the gitlink takes theirs silently; both sides moved stops with UU memory,
unaffected by merge=ours, -X ours or ignore=all.

Gaps: nothing stops a foreign gitlink landing on main, the parent-merge conflict
has no documented resolution, nothing takes in fork memory. A post-merge hook
does not fire on a conflicted merge and cannot dispatch the merger. Same-remote
contributors appear to publish memory to live at parent push, before PR review
(read from the hook, not run).

## Tier paths that reach outside the store

`gitlore_tier_paths` (`scripts/lib/util-config.sh`) prints every
`submodule.*.path` of the memory store's tracked `.gitmodules` unvalidated, and
consumers join it to the memory path: a path that is absolute or holds `..`
reaches outside the store. Flagged medium by the automated commit security
review on 2026-11-12 at `gitlore_retire_store_gates`
(`scripts/lib/session-gate-cleanup.sh`), where the reach is small: in whatever
repository the path names, it deletes a `pre-commit` hook only when that hook
holds gitlore's own wrapper line, and unsets `gitlore.hooksDir`. The other
consumers are unread. Proposed by the review: refuse such a path in
`gitlore_tier_paths`, or require a gitlink (mode 160000) in the memory store's
index. Probed (plans/2026-11-13-parked-red-tests/tier-path-probe.md): the reach
is wider. A reviewed red suite of 12 tests, green under the fix below in a
patched copy, is kept beside it as tier_path_escape.bats.parked, with the fix
text in tier-path-escape-review.md; my human partner sees the fix as part of
this design, not implemented on its own. A `.gitmodules` entry with no gitlink
is treated as a tier everywhere, and with a `..` path `gitlore-push` publishes
the named repository's HEAD to that repository's own `origin` as a new `live`
branch, exit 0 and silent; bare `..` is the parent repository. A tracked symlink
in the store and a newline in the path escape as well; an absolute path does
not, since every consumer prefixes the memory path. Listing only gitlinks of the
memory index, at any merge stage, closes every route but the newline split,
which needs its own drop; refusing `..` alone leaves the symlink route open.
Still open under either fix: the SessionStart tier-description banner reads
`.gitlore-tiers` entries unchecked against the mounted tiers. The code predates
the commit the review ran on.

## Lost tier gitlink recorded only on the remote

A lost tier gitlink recorded only on memory's remote has no remedy once its
recording checkout is gone: a take refuses the incoming commit
(`gitlore_refuse_unresolvable_gitlinks` reads `origin/live:<tier>`), while
`gitlore_resolve_check_pins` and `revert-pin` read only memory's index and local
`live`, so `/gitlore:resolve` reports nothing and the user loops between it and
`/gitlore:merge`. Probed (scratch /tmp/claude/gitlore-fanout/probe-lostpin.md):
the loop reproduces and runs through `/gitlore:push` too. The merge refuses and
names only the recording checkout's `/gitlore:push`; resolve exits 0 saying the
state is healthy and to run `/gitlore:merge`; `revert-pin` says there is nothing
to revert; a push or a memory commit from the second checkout hits the merge's
refusal. The way out is by hand: fast-forward memory's `live` and HEAD to
`origin/live`, after which `revert-pin` and the push work. The tooling's own
push cannot produce the state; a raw push in memory, or a tier remote rewound
and collected, does. Needs a design: no command gitlore prints leads out.

## Recovered tier merge composed inside a gate

`gitlore_adopt_recovered_merge` (scripts/lib/resolve-recovery-repair.sh) still
composes a recovered tier merge up and stages the pair inside a gate, the
per-tier root write this plan replaced with the end-of-run compose; align it or
record why it stays.

## Abort for a prepared tier merge

A tier holding a prepared merge reports `/gitlore:resolve` alone at
SessionStart, and `resolve.sh abort-merge` takes the memory root only, so a
prepared tier merge has no abort command (the plan's mid-merge row gives both
commands for a module). Decide whether abort-merge takes a tier, or whether the
tier's abort stays a hand `git merge --abort`.

## Tier pin held only on a branch other than `live`

A tier pin held only on a remote branch other than `live` reads as unresolvable
at SessionStart and in `/gitlore:resolve`, since both fetch `origin live` only,
as the no-pin-loop plan prescribes.

## Output channels

Output channels: gitlore scripts an agent runs for their report (resolve.sh, the
continuation, the takes) put every `gitlore:` line on stderr and nothing on
stdout; my human partner's rule is all-stdout for a script with no pipeable data
stream, separate streams only when there is one (brief in
plugin-craft/inbox/2026-11-07-brief-agent-output-channels.md). A sweep of the
scripts and their tests, decided as a design change, not slice by slice.

## Tier moves a take or resolve leaves unrecorded

Verified by probe at 35bfbb8 (report in
/tmp/claude/gitlore-release/fork1-verification.md, scratch, may be gone); not
release blockers. Three cases, and no one rule covers them: a compose conflict
reports "the tier moves are staged" while a dormant or blockless moved tier is
not, costing one refused commit and a second `/gitlore:merge`
(resolve-adopt-report.sh:41-44, index-compose-project.sh:339); standalone
`/gitlore:resolve` merging a tier prints "state is healthy" with root not
recording it, one `/gitlore:merge` fixes it; an uncomposed root merge
(continuation.sh:155) records the tier and never composes its line, and the
printed "edit MEMORY.md to retrigger" does nothing, reproduced only from a
hand-built root line under an unmounted prefix. The rule "every exit of a take
run records the tiers it moved" covers the first two only and, on a clean root
behind `origin/live`, manufactures a divergence (observed).

## A push with one unreachable tier

`scripts/push-memory.sh:96` calls `gitlore_take_tiers` bare under `set -e`: a
tier whose local `live` is ahead of HEAD and whose remote is then left untaken
(rc 2, which the take carries past the tier; inside a push
`gitlore_tier_has_arrivals` skips a tier on its `live` whose fetch fails, so a
plain downed remote alone does not reach it) exits the script 2 before
`gitlore_push_stores` records the tiers taken earlier, so a push with one
unreachable tier leaves a taken tier ahead of its pin until the next
`/gitlore:merge` records it (a detour, not a loop). Decide whether the push also
carries the 2 to its end compose.

## Unrecorded tier after a failed fetch

Open design question: after a tier's failed fetch (rc 2, carried), root's
unresolvable-gitlink refusal in `gitlore_merge_stores`
(`gitlore_refuse_unresolvable_gitlinks`, scripts/lib/resolve-merge-stores.sh)
returns 1 and skips the end compose, so a tier taken earlier in the run stays
unrecorded and every memory commit is refused by the pin guard while the other
tier's remote is down; `/gitlore:merge` refuses again at root until it returns.
Needs a clean-root story: `return 2` there sends root into the compose and
manufactures a divergence on a clean root known behind `origin/live`; staging
only, never committing, when root is known behind is the alternative. Probe body
at /tmp/claude/d78-probe/probe.bats (helpers symlinked; copy into tests/ to
run), to become the pin in tests/merge_memory_tiers.bats.

## Cleanups deferred by the 2026-11-10 `/simplify`

Cleanup proposals the 2026-11-10 release `/simplify` deferred as design calls
(each adds a helper, an argument or changes output):

- one `gitlore_fetch_live` for the four "fetch origin live; a missing remote ref
  means empty" copies (session-memory.sh, session-tiers.sh,
  resolve-merge-stores.sh, resolve-take-tiers.sh), which have drifted on fetch
  flags and drop git's progress lines from one session warning if shared
- one `gitlore_tier_pin_relation` on `gitlore_ref_relation` for the five
  functions that place a tier's HEAD against its pin
  (`gitlore_compose_check_pins`, `gitlore_tiers_ahead_of_pin`,
  `gitlore_tiers_off_pin`, `gitlore_tier_pin_absent`,
  `gitlore_repair_moved_carrier`)
- `gitlore-commit` runs `gitlore_compose_pending` twice (commit-memory.sh,
  resolve-sync-memory.sh) with nothing written between, and the pin check three
  times
- a push fetches each tier's `origin live` two or three times and has two
  dirty-tier gates (`gitlore_refuse_dirty_tiers` pre-empts the tier arm in
  `gitlore_merge_one_store`)
- `gitlore_compose`'s bounded three-pass loop works around a pass that is not a
  fixed point (adoption ordered after the down projection)
- `scripts/cc-hooks/index-sync-pre.sh` finds carriers by the glob
  `"$mempath"/*/MEMORY.md` while stamp keys come from `gitlore_active_tiers`,
  two definitions that differ for a nested tier path
- 16 calls pass one message as both arguments of `gitlore_say_for_agent_or_user`
- the scratch-clone test fixture is copied about ten times across helpers and
  suites

## After the pin guard yield

Open after the pin guard yield (the memory commit leaves a tier unrecorded where
`/gitlore:merge` would refuse memory itself; report in
/tmp/claude/gitlore-release/fix-report-pin-yield.md, scratch), for my human
partner: whether D79's "nothing composes or is recorded over it" and the
revert-pin refusal text in `scripts/lib/resolve-unresolvable.sh` ("a memory
commit is refused over the lost pin") take a line about the yielding commit,
which records root's changes over an unchanged lost gitlink; whether
SessionStart says anything about a yielded tier, which the pending and orphan
reports now pass over; whether the yield line takes a terminal arm; whether
D50's rejected list names "a commit-only yield" and "recording the tier with
composed lines at the commit".

## Re-authored recorded tier commit

A recorded tier commit that was re-authored (`move_tier_diverged_off_pin`: the
tier's local `live` behind `HEAD` and lacking the pin) gets the checkout remedy,
which leaves the re-authored commit reachable from the reflog alone, and
`/gitlore:merge` does not converge there: it advances `live` to `HEAD`, records
nothing and leaves the tier beside its pin (probed,
/tmp/claude/gitlore-release/fix-report-beside.md, scratch).

## Installed launcher shims are never refreshed

Nothing refreshes an installed launcher shim: `scripts/install/emit-launcher.sh`
and `scripts/install/global-shim.sh` copy `scripts/install/launcher-shim` once,
at install, so a repository installed before a shim fix keeps the old copy. Met
on 2026-11-14 in the handoff repository, whose `.gitlore/bin/claude` dated from
June still rebuilt PATH with `paste -sd:`, which BSD `paste` refuses for want of
a file operand, so every `claude` launch there ended in "gitlore: real claude
not found"; copying the current shim over it by hand fixed it. Other
repositories installed before the PATH-resolving shim, and a global shim, are
unchecked. Decide whether session start rewrites a shim that differs from the
plugin's, as it already does for the git hook shims, and whether a tracked
`.gitlore/bin/claude` changing under the user is acceptable; a broken shim
cannot report itself, since no session starts through it.

## Hand-run merge refused by `gitlore-add-tier`

A MERGE_HEAD with no state file (a hand-run merge) on the memory root or a
mounted tier is refused by `gitlore-add-tier` naming `/gitlore:resolve`, which
does not complete it (scripts/lib/session-memory.sh:203-210 says look, then
`git merge --abort`).

## Problems in a new tier's own index

A problem in the new tier's own index (a duplicate, welded, interleaved or
conflict-marked line in its carrier) is visible only after the clone, so
`gitlore-add-tier` still exits 0 half-landed on it: the tier is mounted and
listed in `.gitlore-tiers`, root is left dirty and the compose refuses. My human
partner's rule is to fail early on whatever can be detected ahead of the mount;
whether the new carrier can be checked before the first write is open.

## Resolve order: local gates before remote gates

Design fork, found at slice 1's review on 2026-11-19 and not taken: the default
resolve run walks stores one at a time, local gate then remote fetch, and
memory's `ls-remote` probe runs before any gate, so an unreachable memory
remote, or an earlier tier's failed fetch, ends the run before a later store's
head-vs-live divergence is prepared (pre-existing order; before 599cfab3 the
failed origin push ended it the same way). A full fix runs every store's local
gate before any remote gate. Found again at the slice 5 fix review on
2026-11-19: the probe also runs before `gitlore_guard_stale_merge_state` and
`gitlore_resolve_check_pins`, so an unreachable memory remote masks both
reports; the comment above the guard in scripts/resolve.sh says so.

## Fold `docs/decisions.md` into the hub?

Fold `docs/decisions.md` into the hub? Plan
plans/2026-10-31-hub-keeps-conclusions.md: craft stopped recommending the split,
but design.md + decisions.md = 34226 bytes vs the 20000 cap, so a fold needs a
bullet audit moving 14226+ bytes of argument to nodes, then retargeting two
tools. Decide whether, not how; default defer.

## A `claude` run from inside a session is not redirected

A session started through the launcher runs `claude -p …` from its Bash tool, in
the same repository or another gitlore one. The launcher took its own directory
off the `PATH` it passed on, so the inner launch reaches a shim only when a
shell rc or direnv puts one back. A shim it does reach sees `GITLORE_LAUNCHED`
and passes the launch through. Either way the inner session writes auto-memory
to Claude Code's default directory, and its session start stays quiet because
the variable is inherited. Found by the review of 93ac335b on 2026-12-03 with a
stub `claude`; the foreground case is older than that commit, which made
background sessions behave the same. The variable tells the second of two copies
on `PATH` that the first has injected, and it reads the same in an inner launch.

Below an unredirected launch, such as a session outside a gitlore repository,
the inner launch misses the shim the same way, but the variable is unset and
session start warns.

Option, not prototyped: arguments, unlike the environment, are not inherited by
child processes, so the shim could recognise a launch another copy has already
redirected by its own `--settings` value being in the arguments, and redirect
every other launch whatever the variable says. Its price: every unredirected
exec would have to unset an inherited `GITLORE_LAUNCHED`, or session start stays
silent wrongly. It also needs the shim on `PATH` in the inner launch, which the
shortened `PATH` does not give: something in the session, such as a
`SessionStart` hook, would have to put it back.

Open: whether inner sessions write memory often enough to matter, and if so
whether that option is the way to tell the two apart.
