# gitlore Design Decisions

The decisions index of the living design, [design.md](design.md): every decision
the project has taken, as a one-line conclusion, and every rejected alternative,
by name. This is the file to have in front of you when weighing a new decision —
a conclusion missing from here is one that gets re-litigated, silently. The
argument behind each conclusion lives in the `docs/references/` node its group
names, and `tools/check-docs-links.py` gates that every conclusion here has an
argument there and every argument there a conclusion here.

Six clusters are delegated, because each is read only while changing its own
subsystem: the index keeps one entry naming the decisions and their nodes, and
each named node opens with their conclusion lines and names its rejected
alternatives.

---

## Design Decisions

**Branch model** — what `live` is, how a store sits on it, and which side of a
merge is first parent. [branch-model.md](references/branch-model.md)

- **D1** — `live` is the memory trunk, decoupled from the parent's default
  branch
- **D6** — merge direction: the more-authoritative side is the first parent
- **D41** — detached at `live`: one branch model, one commit path, every store

*Rejected:* `live` as a working branch.

**Merge and resolve** — the divergence path. Doing the merge (D3, D7, D9, D13,
D24, D49) in
[merge-and-resolve-decisions.md](references/merge-and-resolve-decisions.md),
publishing (D75, D76, D86, D105) in
[publishing-divergence.md](references/publishing-divergence.md), the
unresolvable pin (D79) in [unresolvable-pin.md](references/unresolvable-pin.md)
and the abort (D81) in
[merge-state-recovery.md](references/merge-state-recovery.md).

**History rewrites** — what a rewritten store publishes, and what a clone on the
old history does: the rewrite record, the crossing and the rebuild (D61, D62,
D63) in [history-rewrites.md](references/history-rewrites.md).

**Approval wording and repo gates** — the one approval wording, and the repo's
own gate and tooling. [commit-gate.md](references/commit-gate.md)

- **D19** — one canonical approval wording, held in the `gitlore:commit` skill
  and nowhere else
- **D82** — the `gitlore:commit` skill triggers on a request to commit memory,
  not on a store that is edited and uncommitted
- **D22** — the memory-hygiene checker is a repo-local gate, not shipped surface
- **D67** — the repo's own gate, test and dev tooling lives in `tools/`, which
  ships nothing, not `scripts/`, which ships whole

*Rejected:* a per-file `dist.include` exclude or allowlist for the tooling ·
tooling left in `scripts/` with its docstrings fixed · a state condition as the
commit skill's trigger.

**Git hooks** — what `pre-push` does inside a parent git operation, and the
pointer invariant that rests on it. [git-hooks.md](references/git-hooks.md); D99
in
[pre-push-foreign-pin.md](references/pre-push-foreign-pin.md)

- **D46** — a parent commit is never rewritten to re-pin memory
- **D50** — the commit path writes no index: a pending compose, a tier off its
  pin outside the yield to the take, or a compose problem in an index file it
  changes aborts it, naming the remedy; each tier's gitlink is staged as its
  commit lands
- **D99** — `pre-push` refuses, on any branch, a pushed tip whose memory pin
  memory's `live` lacks

*Rejected:* a tip amend to re-pin memory · composing at the commit · committing
through a tier ahead of its pin · a marker file recording landed tiers for the
retry · a CI check · a post-merge warning · a one-shot config override · a url
check in `pre-push` · a commit-only yield · recording the tier with composed
lines at the commit.

**Memory entry points** — satisfying FR11 and FR8 with no parent commit or push
in flight.
[memory-entry-points.md](references/memory-entry-points.md)

- **D16** — a standalone memory-commit entry point, called with the approved
  summary
- **D20** — a push entry point the skill calls directly, with no trigger file

*Rejected:* triggering a memory commit through a parent commit · reimplementing
the sentinel, `push HEAD:live` and merge-state logic in a caller · a caller that
pre-writes the commit-message file · a `Stop` hook to generate the commit
message · `PostToolUse` on every memory `Write`/`Edit` · an interactive prompt
inside the `pre-commit` hook · an in-session diff dump for commit review · an
end-of-session trigger in the `push` skill's description.

**Who commits memory** — the agent's own act, never a parent-commit side effect
or a hook's.
[memory-commit-ownership.md](references/memory-commit-ownership.md)

- **D58** — a memory commit is the agent's own act, never a side effect of a
  parent commit: `commit-memory.sh` is the one commit path and stages the moved
  gitlink, and no parent `pre-commit` hook commits or nudges
- **D70** — the agent commits through the `gitlore:commit` skill, the approved
  summary on `gitlore-commit`'s stdin, one `== <store> ==` section per changed
  store, never through a file; no hook makes or gates an authoring commit
- **D88** — a tier move a take staged lands in the take's canned bookkeeping
  commit, ahead of the approved commit, unless those moves are its only change

*Rejected:* the hook standing down on a missing approval · a `PreToolUse` hook
constraining the agent's git operations · an intent file and a `PostToolBatch`
hook as a fallback for a denied call · a submodule `pre-commit` gate behind the
conversational approval · a bare `commit-memory.sh` retrying on an approval left
on disk · the summary transported through a well-known path in the parent
working tree · unsetting `GIT_AUTHOR_*` and `GIT_COMMITTER_*` before every store
commit · keeping the `gitlore.*Command` discovery keys alongside the `bin/`
names · a canned paragraph naming the moves appended to the approved message · a
summary paragraph the commit skill drafts for the staged moves · the staged
moves riding the approved commit unmentioned.

**Install-time and platform surfaces** — install and `pre-push` wiring (D45,
D85, D103, D104) in [installation.md](references/installation.md), the memory
remote (D8, D64, D65, D80) in [memory-remote.md](references/memory-remote.md),
the hook wrappers (D5, D11) in [hook-wrappers.md](references/hook-wrappers.md),
the upgrade notice (D21) in
[plugin-upgrade-notice.md](references/plugin-upgrade-notice.md), the Claude Code
workarounds (D15, D23, D51, D60) in [cc-platform.md](references/cc-platform.md),
and the Vibe port (D90, D91, D93, D94, D95) in
[vibe-platform.md](references/vibe-platform.md) and its merge dispatch (D96) in
[vibe-merge-dispatch.md](references/vibe-merge-dispatch.md).

**Memory redirect** — the launch-time shim and its refusals (D10, D68) in
[memory-redirect-decisions.md](references/memory-redirect-decisions.md); the
mechanism is in [memory-redirect.md](references/memory-redirect.md).

**The session** — what SessionStart says to whom, why it moves memory nowhere,
and what it keeps every store from staging: (D14, D59, D74, D83, D84, D98) in
[session-decisions.md](references/session-decisions.md) and the store exclude
(D89) in [store-exclude.md](references/store-exclude.md); the wiring is in
[session.md](references/session.md).

**Active recall** — why recall is a skill the agent runs itself, and what a
subagent is told so it can. [active-recall.md](references/active-recall.md)

- **D18** — active recall is a skill the agent runs itself, at the moments FR16
  names and on the user's request: no hook serves the bodies, no state
- **D87** — a `SubagentStart` hook gives every subagent but a fork one line
  naming the store and its index, read once before a recall; Vibe has none (D93)
- **D92** — a recall decides from the index copy in context, and Reads the index
  once where no whole copy is

*Rejected:* hook-side injection of the bodies from a request file the agent
writes · a `PreToolUse` deny on the first durable write of an episode · the
store line carried by each dispatch prompt · the whole index injected into every
subagent · a Read of the index before every recall · recall triggered by a token
in a tool result.

**Tiered memory** — D17 is the call; retrieval and routing (D26–D28) in
[tiered-memory.md](references/tiered-memory.md), mounting (D32, D33, D71) in
[tier-mount.md](references/tier-mount.md), composition (D29–D31, D36–D37) in
[index-composition.md](references/index-composition.md), its reports (D34, D35,
D57) in [composition-reports.md](references/composition-reports.md), the
authoring-time sync (D38–D40) in
[index-authoring-sync.md](references/index-authoring-sync.md), authoring
guidance (D47, D48, D69) in
[memory-authoring-guidance.md](references/memory-authoring-guidance.md), the
tier stores (D42, D43) in [tier-stores.md](references/tier-stores.md), the take
(D77, D78) in [take-and-compose.md](references/take-and-compose.md), tier merges
(D44) in [tier-conflicts.md](references/tier-conflicts.md), arrival repair and
the merged-index gate (D52) in
[tier-arrival-repair.md](references/tier-arrival-repair.md), and removing a tier
pointer (D66) in [index-drift-fixes.md](references/index-drift-fixes.md).

- **D17** — FR15: nested tier submodules plus a structurally composed root
  index; a tier's gitlink is what root last composed against

**Design history** — how the design's changelog is kept, and where a retired
decision goes. [design-history.md](references/design-history.md)

- **D72** — git history is the design's changelog, with no dated records: an
  inverted or retired decision is deleted from the index and its node, its why
  in the deleting commit, and its number is not reused

*Rejected:* keeping the existing records frozen while writing no new ones ·
splitting `changelog.md` by period to pass the size check · a "retired
decisions" section in `decisions.md`.

**Artifact size** — the byte cap over everything a reader takes in at one go,
and the toolkit check that gates it.
[artifact-size.md](references/artifact-size.md)

- **D73** — 20000 bytes a file, 10000 for a `SKILL.md`, checked by the toolkit's
  `check-size` over every file git does not ignore, scripts, hooks and suites
  included

*Rejected:* raising the cap · gating tokens instead of bytes · leaving the rule
a convention with no checker · a separate checker script for the source tree ·
counting only shell files, not python · keeping the line check beside the byte
check.

---

## Rejected Alternatives

Each is named on the *Rejected* line of its decision group above, or in its
delegated node's opening, and argued in the node. A decision later inverted or
retired is deleted from the index and its node, with its why in the deleting
commit (D72).
