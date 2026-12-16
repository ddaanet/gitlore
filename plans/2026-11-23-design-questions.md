# Design questions

Decided in the 2026-12-15 design pass; each section ends with its decision and
the `TODO.md` entry carries the work. The rest is in `TODO.md`.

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

Gaps: pre-push refuses a foreign memory pin (D99,
docs/references/pre-push-foreign-pin.md); nothing stops a foreign memory url
landing on main. The url check was removed; if it returns, once the need is
established, it is a pre-commit hook whose remedy is fixing either diverging url
by hand. The parent-merge conflict resolves to memory's own `HEAD`
(docs/references/branch-model.md); taking in fork memory is dropped. A
post-merge hook does not fire on a conflicted merge and cannot dispatch the
merger. A same-remote contributor's `git push origin feature` publishes their
memory commits to the memory remote's `live` before any PR review, even when the
parent remote then rejects the branch (probed 2026-12-05). That is the model:
write access to the memory remote authorizes pushing to `live`, and no memory
review is involved. A contributor without it would publish memory for
integration on a named branch of the memory remote rather than on `live`. How
such a branch is integrated is deferred until an outside contributor's memory
first arrives.

Decision, 2026-12-15: deferred until the first outside contributor's PR carries
a memory pin or module URL. A tier pin held only on a remote branch other than
`live` reads as unresolvable at SessionStart and in `/gitlore:resolve`, which
fetch `origin live` only (the no-pin-loop plan); that is the same case and is
designed with this one.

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

Decision, 2026-12-15: `gitlore_resolve_check_pins` and `revert-pin` read
`origin/live:<tier>` as the take does, and `/gitlore:resolve` reports the state
with the fast-forward of memory's `live` and HEAD to `origin/live` as a verbatim
command. It fixes nothing itself, and adds no command.

## Abort for a prepared tier merge

A tier holding a prepared merge reports `/gitlore:resolve` alone at
SessionStart, and `resolve.sh abort-merge` takes the memory root only, so a
prepared tier merge has no abort command (the plan's mid-merge row gives both
commands for a module). Decide whether abort-merge takes a tier, or whether the
tier's abort stays a hand `git merge --abort`.

Decision, 2026-12-15: no `abort-merge` argument. Probed in a bats fixture: a
hand `git -C <tier> merge --abort` leaves the state file, and the next
`resolve.sh` run discards it as cleared out from under gitlore, then prepares
the merge again while the divergence stands, as `abort-merge` does at the root.
The tier's SessionStart notice and the resolve skill's abandon section name the
hand command.

## Output channels

Output channels: gitlore scripts an agent runs for their report (resolve.sh, the
continuation, the takes) put every `gitlore:` line on stderr and nothing on
stdout; my human partner's rule is all-stdout for a script with no pipeable data
stream, separate streams only when there is one (brief in
plugin-craft/inbox/2026-11-07-brief-agent-output-channels.md). A sweep of the
scripts and their tests, decided as a design change, not slice by slice.

Decision, 2026-12-15: deferred. The agent sees both streams of its Bash call, so
nothing is lost today. Trigger: a harness or channel seen dropping stderr from
an agent's report.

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

Decision, 2026-12-15: deferred, together with the next section. Trigger: a
session reports a refused memory commit, or a "state is healthy" line, that one
`/gitlore:merge` then changes. Re-probe from a fixture first, since the probe's
report is gone.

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

Decision, 2026-12-15: same class as the section above; deferred with it, and the
push keeps exiting 2 without a recording compose.

## Unrecorded tier after a failed fetch

Decided below, 2026-12-15: after a tier's failed fetch (rc 2, carried), root's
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

Decision, 2026-12-15: when a tier's fetch failed (rc 2 carried) and root hits
the unresolvable-gitlink refusal, the compose runs staging only and never
commits, which records the moved tier without manufacturing a divergence on a
clean root behind `origin/live`, as `gitlore_adopt_recovered_merge` stages
without a bookkeeping commit. Not behind: the existing path. The probe is gone:
rebuild its case (tier A taken, tier B's remote down, root clean and behind) as
the pin in `tests/merge_memory_tiers.bats`.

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

Decision, 2026-12-15: all eight are kept, each as its own `TODO.md` entry and
its own commit, triggered by the fixes of the lost-gitlink and failed-fetch
sections landing, which edit the same files.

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

Decision, 2026-12-15: D79 and the `revert-pin` refusal text take a clause that
the commit yields where the take would refuse for uncommitted changes (D50), and
D50's rejected list names the two alternatives. SessionStart reports nothing
about a yielded tier and the yield line gets no further arm.

## Re-authored recorded tier commit

A recorded tier commit that was re-authored (`move_tier_diverged_off_pin`: the
tier's local `live` behind `HEAD` and lacking the pin) gets the checkout remedy,
which leaves the re-authored commit reachable from the reflog alone, and
`/gitlore:merge` does not converge there: it advances `live` to `HEAD`, records
nothing and leaves the tier beside its pin (probed,
/tmp/claude/gitlore-release/fix-report-beside.md, scratch).

Decision, 2026-12-15: `/gitlore:merge` is unchanged, since a rewritten tier
history is outside the ratchet model. The checkout remedy first names
`git -C <tier> branch <name> HEAD` so the re-authored commit stays reachable.
Re-probe from the fixture first, the report being gone.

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

Decision, 2026-12-15: session start reports a per-repo or global shim that
differs from the plugin's, with a verbatim copy command, and never rewrites it
(teammates on different plugin versions would overwrite a tracked file). The new
shim's failure message names the repair. Check the other installed shims first,
read-only.

## Hand-run merge refused by `gitlore-add-tier`

A MERGE_HEAD with no state file (a hand-run merge) on the memory root or a
mounted tier is refused by `gitlore-add-tier` naming `/gitlore:resolve`, which
does not complete it (scripts/lib/session-memory.sh:203-210 says look, then
`git merge --abort`).

Decision, 2026-12-15: `add-tier.sh` tells the two cases apart by the state file.
A merge gitlore prepared keeps the `/gitlore:resolve` text; a hand-run merge
gets session start's wording (look, then `git merge --abort` only on
confirmation), with a bats case for each.

## Problems in a new tier's own index

A problem in the new tier's own index (a duplicate, welded, interleaved or
conflict-marked line in its carrier) is visible only after the clone, so
`gitlore-add-tier` still exits 0 half-landed on it: the tier is mounted and
listed in `.gitlore-tiers`, root is left dirty and the compose refuses. My human
partner's rule is to fail early on whatever can be detected ahead of the mount;
whether the new carrier can be checked before the first write is open.

Decision, 2026-12-15: `git clone` the tier to `$mempath/$name`, check its
carrier before `submodule add` and before any write to root, remove that clone
and exit non-zero on a problem, and let `submodule add --name` adopt the clone
otherwise. Probe the adoption first, with the `.gitmodules` URL rewrite; the
fallback is a scratch clone.

## Resolve order: local gates before remote gates

Design fork, found at slice 1's review on 2026-11-19 and not taken: the default
resolve run walks stores one at a time, local gate then remote fetch, and
memory's `ls-remote` probe ran before any gate, so an unreachable memory remote,
or an earlier tier's failed fetch, ends the run before a later store's
head-vs-live divergence is prepared (pre-existing order; before 599cfab3 the
failed origin push ended it the same way). A full fix runs every store's local
gate before any remote gate. Found again at the slice 5 fix review on
2026-11-19: the probe also runs before `gitlore_guard_stale_merge_state` and
`gitlore_resolve_check_pins`, so an unreachable memory remote masks both
reports; the comment above the guard in scripts/resolve.sh says so.

Decision, 2026-12-15: move the `ls-remote` probe after the stale-merge guard and
the pin check, with a bats case for each masked report. The two-pass restructure
of the store loop waits for a report of an unreachable remote masking a later
store's local divergence.

## The compose loop and a refusal after a write

The three-pass loop in `gitlore_compose` is not removable by reordering the pass
(tried 2026-12-16; both points reproduced from hand-built fixtures at
`62f1dcf9`). The loop stays and its cleanup entry is closed.

- A tier ahead of its pin, root forked from `live` and dirty only by an
  unterminated `MEMORY.md`: pass 1 yields the tier and writes root, which leaves
  the store clean, so pass 2 no longer yields and refuses the pin.
  `gitlore_compose` returns 1 with the refusal alone, although it wrote root,
  and `composed memory/MEMORY.md` is lost.
- The down projection's order merge is not idempotent. With HEAD root
  `b e c a f`, working root `b e f d a c` and carrier `e b c f`, pass 1 writes
  the carrier as `e b c f d a` and pass 2 as `e f d a c b`. One pass would write
  different bytes, so removing the loop changes the order merge (D37).

Adoption also needs a second pass, and that reason alone is fixable inside one.
