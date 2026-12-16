# Merge and resolve decisions — D3, D7, D9, D13, D24, D49

Why the divergence path in [merge-and-resolve.md](merge-and-resolve.md) has that
shape — how work splits between the scripts and the agent, and the sub-agent
dispatch the directive has to authorize for itself.

- Doing the merge — **D3** ordinary checkout during resolve, not git plumbing ·
  **D7** scripts decide, the agent handles language · **D9** a sub-agent
  synthesizes the merge (requires the experimental flag) · **D13** a
  lock-contention retry wrapper guards mutating memory git calls · **D24** a
  directive that names a sub-agent carries its own authorization · **D49** merge
  commits are canned and unprompted, and an explicit take commits its own
  bookkeeping

*Rejected:* `git commit-tree` plus `git update-ref` for the resolve merge · a
temporary worktree for resolve · `claude --print` for conflict resolution ·
single-agent resolve with a post-hoc context refresh.

The rest of the merge-and-resolve group concludes in its own nodes: publishing
(D75, D76, D86, D105) in [publishing-divergence.md](publishing-divergence.md),
the unresolvable pin (D79) in [unresolvable-pin.md](unresolvable-pin.md) and the
abort (D81) in [merge-state-recovery.md](merge-state-recovery.md).

---

## Decisions — D3, D7, D9, D13, D24, D49

**D3 — Ordinary checkout during resolve, not git plumbing**

`git commit-tree` + `git update-ref` were designed to avoid checking `live` out
in a linked worktree, and rejected: standard porcelain is easier to reason about
than low-level plumbing, and the merge has to leave a conflicted worktree for
the resolver to read anyway.

Under D41's detached model ([branch-model.md](branch-model.md)) the prepare uses
`checkout --detach <authority>`, so there is no checkout lock and no contention
to fail on: any number of worktrees can sit on the same commit.

**D7 — Scripts decide, agent handles language**

Detection and branching logic (remote provider, merge state, divergence flavor)
lives in shell scripts that output structured results. The agent handles
language-level work: summarizing memory changes, synthesizing merged memory
content, communicating with the user, and answering clarification questions for
sub-agents.

Benefits:

- **Deterministic and testable:** scripts can be unit-tested; model behavior
  can't.
- **Auditable:** git plumbing is visible in code, not hidden behind
  natural-language reasoning.
- **Stable across model versions:** logic that must not drift doesn't rely on
  the model.

Load-bearing for `/gitlore:resolve`: the script determines divergence flavor,
selects plumbing sequences, and dispatches the sub-agent with a scoped context.
The agent never decides which git commands to run.

**D9 — Sub-agent for merge synthesis (requires experimental flag)**

`/gitlore:resolve` dispatches a sub-agent with fresh context for merge
synthesis. The parent session's in-memory context reflects the pre-merge state
of files; after `git merge --no-commit --no-ff` rewrites them on disk, the
parent's assumptions are stale. A sub-agent reads the post-merge state freshly,
avoiding stale-context writes.

The sub-agent + SendMessage pattern requires
`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`. Install checks for the flag and offers
to enable it. Known limitations (no session-resumption for in-process teammates,
task-status lag) are documented; they do not affect the gitlore use case, which
runs the sub-agent within a single live session.

When the flag stabilizes or the feature becomes default, the install-time check
becomes a no-op. No other design changes needed.

**D13 — Lock-contention retry wrapper for mutating memory git calls**

SessionStart, `commit-memory.sh`, `pre-push`, and `/gitlore:resolve` all run
`git -C <mempath> …` against the memory submodule. Concurrent Claude sessions
(or a session racing its own background work) can collide on the index/ref lock,
and a transient `index.lock` / `cannot lock ref` failure would abort the
operation — blocking a commit or push, or stranding SessionStart under `set -e`.
The fix is `gitlore_git` (`scripts/lib/util.sh`), a drop-in wrapper that retries
`git "$@"` on transient lock contention with exponential backoff. The default
schedule (`0.1 0.2 0.4 0.8 1.6 3.2 3.7`) sums to exactly 10.0s wall-clock — the
last term is the budget remainder, not a doubled value — and is overridable via
`GITLORE_GIT_RETRY_SCHEDULE` (tests set it to zeros for instant runs).

Only lock-contention failures retry, recognized by `gitlore_git_is_lock_error`
matching `index.lock`, `file exists`, `unable to create …*.lock`,
`cannot lock ref`, and `another git process`. Every other failure fails fast —
retrying a real error wastes the budget. The final attempt's stderr and exit
code surface unchanged and stdout passes through untouched, so the wrapper is
transparent to callers. Applied to mutating calls only (`branch`, `checkout`,
`merge`); read-only probes never take the lock and stay on plain `git`.

**D24 — A directive that names a sub-agent carries its own authorization**

The reader of a gate's stderr is the agent, and above every surface a repo
controls sits a harness rule —
*do not call the AgentTool unless the user requested it* — with no scope and no
rationale, which nothing in a `CLAUDE.md`, a skill or a memory file can qualify.
Every other blocking gitlore directive asks for an act the agent performs
itself: draft the approval summary, run the commit. The merge directive is the
only one whose execution needs someone else's permission, and naming the
sub-agent does not grant it — read literally,
*dispatch the memory-merger sub-agent with state file:* describes an option, so
an agent meeting it reports the blocker and stops mid-push.

The directive therefore states the licence instead of assuming it: **the git
operation that triggered the merge is itself the request for the dispatch.**
That satisfies the harness rule as written, so no exception, override or
per-machine configuration is needed. Keeping the argument in the text is what
scopes it — the authorization is visibly *this* dispatch's, derived from *this*
operation, never a general licence to skip a permission gate. The directive also
separates the two approvals it carries: the dispatch needs none, the merge the
sub-agent proposes still does, and the continuation line says so. The name is
emitted plugin-qualified (`gitlore:memory-merger`) because a bare one fails
discovery. `gitlore_emit_merge_directive` is the single emitter, so the shape
reaches every yield that asks for the sub-agent — a fresh preparation, a stale
state file with its `MERGE_HEAD` intact, a staged merge whose pointers were
restored — and any directive added later that names a sub-agent.

**Rejected: putting the qualification anywhere but the directive.** Amending the
harness rule in the consumer's own configuration ("…unless a hook directive
instructs it") edits something that is not user configuration, and repeats per
machine. Recording it as a memory fact makes every consumer learn separately
what one directive could say once, and a reader whose store lacks the fact meets
the same wall. Leaving the agent to infer authorization from context is exactly
the inference the blanket rule exists to remove.

**D49 — Merge commits are canned and unprompted; an explicit take commits its
own bookkeeping**

Both parents of every gitlore merge already passed an approval gate: the local
side at its own FR11 commit, the upstream side in the repo that published it. A
merge introduces no unapproved content, so prompting the user gates a decision
already made — a merge is automated from their perspective, and merge and
bookkeeping commits are FR11's stated exemption. So is the commit a take makes
to repair an arriving index the root cannot adopt, which restructures lines
upstream already approved and adds no text (D52, in
[tier-arrival-repair.md](tier-arrival-repair.md)). The parent agent still
reviews the sub-agent's synthesis before the continuation runs; that check is
the reviewer's, not the user's.

The messages are canned, shaped for each commit's readers. A **merge commit**,
in whichever store diverged, is `merge <merged-repo> from <consumer>` — repo
from the store's remote url, consumer from the parent working tree, because a
shared tier's history is read by every repo that mounts it and the subject
should say which one landed the merge. Its body lists the subjects of the
**second-parent (local) side**: what the merge brought *into* `live`. The local
repo is the only consumer that cares what was new in `live`; everyone else
already holds the first-parent side, and what the merge contributed is the news
— git's own `--log` convention under D6's direction. A
**take's bookkeeping commit**, in the memory root, is
`Update MEMORY.md for <tiers> tier merge.` with the taken tier subjects as its
body, so a fast-forward take — which creates no tier commit — is still recorded;
it is one commit at the end of the run, naming every tier the run moved.

The line between committing and not is **intention**. An explicit operation —
`/gitlore:merge`, `/gitlore:push`, a resolve continuation servicing an explicit
commit or push — leaves a clean store, committing its bookkeeping and advancing
`live`; SessionStart takes nothing and commits nothing (D59). One guard
survives: a root store that held unapproved work before the take gets the moves
staged and not committed (D77), because a canned `commit` may only ever carry
what the take itself staged. And push takes upstream under the same decision —
attempt → take → attempt again — so only a genuine divergence yields to
`/gitlore:resolve`, and the report credits only tips the store held before the
run: a take is not a publication.

## Rejected alternatives

**`git commit-tree` + `git update-ref` for the resolve merge.** Low-level
plumbing to avoid checking a branch out. Unnecessary — the merge prepares with
`checkout --detach <authority>`, which is ordinary porcelain, easier to reason
about, and cannot collide with another worktree because nothing is ever checked
out as a branch (D3, D41).

**A temporary worktree for resolve.** Indirection with no payoff; the store's
own worktree is where the merge belongs.

**`claude --print` for conflict resolution.** No session context, no way to ask
the user, no memory of what produced the changes.

**Single-agent resolve with a post-hoc context refresh.** The parent's in-memory
picture of the files is pre-merge and stale the moment git rewrites them on
disk. A sub-agent reads the post-merge state fresh (D9).
