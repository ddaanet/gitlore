# gitlore Design Decisions

The decisions index of the living design, [design.md](design.md): every decision
the project has taken, as a one-line conclusion, and every rejected alternative,
by name. This is the file to have in front of you when weighing a new decision —
a conclusion missing from here is one that gets re-litigated, silently. The
argument behind each conclusion — what was weighed, what was rejected, and why —
lives in the `docs/references/` node its group names, one hop away, and
`tools/check-docs-links.py` gates that every conclusion here has an argument
there and every argument there a conclusion here.

Two clusters are delegated, because each is read only while changing its own
subsystem. The index keeps one entry naming the decisions and their nodes; for
the install-time and platform surfaces each node opens with the conclusion lines
and the rejected alternatives by name, in this file's form; for tiered memory
each node concludes in its opening and names its rejected alternatives there.

---

## Design Decisions

**Branch model** — what `live` is, how a store sits on it, and which side of a
merge is first parent. [branch-model.md](references/branch-model.md)

- **D1** — `live` is the memory trunk, decoupled from the parent's default
  branch
- **D6** — merge direction: the more-authoritative side is the first parent
- **D41** — detached at `live`: one branch model, one commit path, every store

*Rejected:* `live` as a working branch.

**Merge and resolve** — the divergence path.
[merge-and-resolve.md](references/merge-and-resolve.md)

- **D3** — ordinary checkout during resolve, not git plumbing
- **D7** — scripts decide, the agent handles language
- **D9** — a sub-agent synthesizes the merge (requires the experimental flag)
- **D13** — a lock-contention retry wrapper guards mutating memory git calls
- **D24** — a directive that names a sub-agent carries its own authorization
- **D49** — canned unprompted merge commits; takes commit their bookkeeping
- **D75** — a push publishes each store as soon as it is ready: a repaired tier
  goes to its remote even when a later store fails; a merge landed for a push is
  local, and the rerun push publishes it
  ([publishing-divergence.md](references/publishing-divergence.md))
- **D76** — the position line names `/gitlore:push` for any divergence, a `HEAD`
  forked from local `live` included, and `/gitlore:merge` only when the take is
  a fast-forward plus the canned bookkeeping commit: a divergence makes the
  fast-forward impossible, a tax on every later upstream update, and the push
  prepares the merge and its rerun publishes it
  ([publishing-divergence.md](references/publishing-divergence.md))
- **D79** — an unresolvable pin, a recorded commit its repository lacks, is an
  integrity error at every level: nothing composes or is recorded over it; a
  tier gitlink is published by the checkout that recorded it or reverted whole
  by `/gitlore:resolve`, and the parent's pin on memory has no command
  ([unresolvable-pin.md](references/unresolvable-pin.md))
- **D81** — `resolve.sh abort-merge` restores a prepared merge under git's
  `reset --merge` contract, aimed at the pending commit
  ([merge-state-recovery.md](references/merge-state-recovery.md))
- **D86** — only `/gitlore:push` publishes, a parent `git push` included;
  `/gitlore:resolve` lands locally, so a push that met a divergence is finished
  by pushing again; only install and add-tier create remotes
  ([publishing-divergence.md](references/publishing-divergence.md))

*Rejected:* `git commit-tree` plus `git update-ref` for the resolve merge · a
temporary worktree for resolve · `claude --print` for conflict resolution ·
single-agent resolve with a post-hoc context refresh · holding a repaired tier
back until memory can record it · resolve publishes what it lands · a no-publish
mark on the merge state · publishing from `/gitlore:merge` · hinting
`/gitlore:merge` for a divergence · hinting `/gitlore:resolve` for a `HEAD`
forked from local `live` · a fallback base for the compose · a reset of memory's
`live` past the commit that recorded a lost pin · reverting only the gitlink
line · a command or a url change for the parent's pin · a healthy report over an
unresolvable pin · a hand-rolled keep, drop or refuse list for the abort.

**History rewrites** — what a rewritten store publishes, and what a clone on the
old history does. [history-rewrites.md](references/history-rewrites.md)

- **D61** — a rewritten store publishes a rewrite record: an append-only
  `gitlore/rewrites` branch whose tree is a format version and one flat map of
  every commit id the rewrites changed; the old history stays on an archive
  branch gitlore never fetches
- **D62** — a divergence whose local side holds a recorded old commit is
  refused, naming the crossing script; nothing repairs it automatically
- **D63** — a damaged record is rebuilt from scratch from the commit-maps at
  hand: the record branch is deleted on the remote and each commit-map is
  recorded again, oldest rewrite first; nothing salvages it in place

*Rejected:* no guard · an automatic crossing at the yield · matching commits
without a map · a path-keyed map · an external cache · a record force-pushed as
a single commit · the old tip as a parent of the record · guarding the parent
repository · an in-place salvage of a damaged record · a leased replacement of a
damaged record.

**Approval wording and repo gates** — the one approval wording, and the repo's
own gate and tooling. [commit-gate.md](references/commit-gate.md)

- **D19** — one canonical approval wording, held in the `gitlore:commit` skill
  and nowhere else
- **D82** — the `gitlore:commit` skill triggers on a request to commit memory,
  not on a store that is edited and uncommitted
- **D22** — the memory-hygiene checker is a repo-local gate, not shipped surface
- **D67** — the repo's own gate, test and dev tooling lives in `tools/`, not
  `scripts/`: `dist.include` lists `scripts` whole, so anything there ships, and
  `tools/` is not listed

*Rejected:* a per-file `dist.include` exclude or allowlist for the tooling ·
tooling left in `scripts/` with its docstrings fixed · a state condition as the
commit skill's trigger.

**Git hooks** — what `pre-push` does inside a parent git operation, and the
pointer invariant that rests on it.
[git-hooks.md](references/git-hooks.md)

- **D46** — a parent commit is never rewritten to re-pin memory
- **D50** — the commit path writes no index: a store whose indexes a compose
  pass would change aborts, naming them and `gitlore-compose`; so does a tier
  off its pin (every mounted tier; one ahead of it, or beside it and forked from
  its own `live`, naming the take) and a compose problem in an index file the
  commit changes, while every other compose refusal reports; the pin guard
  yields a tier whose remedy is the take where the take would refuse for
  uncommitted changes, in memory or in a mounted tier; the commit then records
  memory's own changes, leaves that tier unrecorded and names the take; each
  tier's gitlink is staged as its commit lands, so a run interrupted before
  memory's commit completes on a retry whose summary is drafted for the stores
  as they stand, and a take or push that would move memory onto its remote
  before it refuses memory for the staged gitlink, naming the commit

*Rejected:* a tip amend to re-pin memory · composing at the commit · committing
through a tier ahead of its pin · a marker file recording landed tiers for the
retry.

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
inside the `pre-commit` hook · an in-session diff dump for commit review.

**Who commits memory** — the agent's own act, never a parent-commit side effect
or a hook's.
[memory-commit-ownership.md](references/memory-commit-ownership.md)

- **D58** — a memory commit is the agent's own act, never a side effect of a
  parent commit: `commit-memory.sh` is the one commit path and stages the moved
  gitlink; the parent `pre-commit` hook and its nudge are retired
- **D70** — the agent commits memory itself through the `gitlore:commit` skill,
  the approved summary on `gitlore-commit`'s stdin as a quoted heredoc, one
  `== <store> ==` section per store that changed; no hook makes an authoring
  commit, no git hook gates one, and the summary travels with the call, never
  through a file; callers reach the three entry points by the plugin `bin/`
  names `gitlore-commit`, `gitlore-push` and `gitlore-merge`, and the
  `gitlore.*Command` keys retire
- **D88** — a tier gitlink staged ahead of the one memory's `HEAD` records, as a
  take on a root holding other work leaves it, lands in the take's canned
  bookkeeping commit, root's index composed against `HEAD` for those tiers
  alone, ahead of the approved commit, whose message stays the approved text;
  records that are the commit's only change, with no dirty tier and no root
  change of its own, keep one commit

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

**Install-time and platform surfaces** — read while changing install, the memory
remote, the hook wrappers, the upgrade notice, a Claude Code workaround or the
Mistral Vibe port, not while reasoning about memory itself. Each node opens with
its conclusions and names its rejected alternatives: install (D25, D45, D85) in
[installation.md](references/installation.md), the memory remote (D8, D64, D65,
D80) in [memory-remote.md](references/memory-remote.md), the hook wrappers (D5,
D11) in [hook-wrappers.md](references/hook-wrappers.md), the plugin-upgrade
notice (D21) in [plugin-upgrade-notice.md](references/plugin-upgrade-notice.md),
the Claude Code platform workarounds (D15, D23, D51, D60) in
[cc-platform.md](references/cc-platform.md), and the Mistral Vibe port (D90,
D91, D93, D94, D95) in [vibe-platform.md](references/vibe-platform.md) and its
merge dispatch (D96) in
[vibe-merge-dispatch.md](references/vibe-merge-dispatch.md).

**Memory redirect** — [memory-redirect.md](references/memory-redirect.md)

- **D10** — the redirect is a launch-time `--settings` shim, not a project
  setting; a verb that opens no session passes through, and Remote Control gets
  the settings as a file after its verb
- **D68** — the shim injects only the memory submodule's own path, refusing
  cheapest first: a control character (the path unshown); an absolute path; a
  `..` or `.` component; a `.git` or `.gitlore` component, or a `.claude`
  component not followed directly by `memory`, all case-insensitive; a nearest
  existing ancestor that does not resolve under the physical root, or whose
  resolved path plus the part not yet created is the root or breaks the same
  control-directory rule; a path the index does not hold only as mode-160000
  entries, at any stage. A refusal is one stderr line, then claude launches
  unredirected

*Rejected:* `autoMemoryDirectory` in project settings · the same key in global
`~/.claude/settings.json` · `CLAUDE_COWORK_MEMORY_PATH_OVERRIDE` via `.envrc` ·
an explicit `gitlore` launch command instead of shadowing `claude` · a
lookup-only strip · header recognition · a forward-only search · injecting after
the subcommand · canonicalizing the memory directory alone · a `*..*` glob for
traversal · a silent passthrough on refusal · patching a consumer's generated
copy · containment under the root as the whole test · refusing every `.claude`
component · requiring exactly one index entry · reading the gitlink from `HEAD`
instead of the index.

**The session** — what SessionStart says to whom, why it moves memory nowhere,
and what it keeps every store from staging.
[session-decisions.md](references/session-decisions.md); the wiring itself is in
[session.md](references/session.md)

- **D14** — user-facing SessionStart output goes on `systemMessage`
- **D59** — SessionStart moves no module; every advance is an explicit take or
  push
- **D74** — compose only where the edit happens: `PostToolBatch`, the mount and
  an explicit take are the only writers of an index, `gitlore-compose` clears
  what no batch will, and the commit aborts on a pending compose; SessionStart
  reports and writes no index, because anything `PostToolBatch` did not compose
  is assumed to be an exterior change and failing on it beats silently fixing it
- **D83** — SessionStart bounds every fetch it makes by `GITLORE_FETCH_TIMEOUT`
  seconds (default 5) and reports `timed out after <n>s`; it fetches each
  store's `live` once and its yield checks reuse that outcome; the
  `PostToolBatch` pass runs no fetch; the `submodule update --init` clone of a
  store not materialized is not bounded
- **D84** — SessionStart reports every store's position in one line,
  `gitlore: Run <command> (memory in sync; ddaanet diverged)`, or with no
  command `gitlore: memory in sync; ddaanet in sync`; the words are `in sync`,
  `N ahead`, `N behind`, `diverged`, `unreachable`; the command is
  `/gitlore:push` when any store is ahead or diverged, else `/gitlore:merge`
  when any is behind, else none, and none while memory holds a merge, whose
  report names the remedy; `unreachable` replaces the local position and names
  none; a store with its own message and no push or merge is left out
- **D89** — SessionStart writes a block into the local exclude file of memory
  and of each mounted tier, install, on every run, into that of memory and each
  mounted tier, and `add-tier` into that of the tier it mounts, ignoring root
  dot-entries (`/.*`) except `.gitlore-tiers`, `.gitmodules`, `.gitignore` and
  `.gitattributes`, so the command sandbox's masks at a store root are never
  staged; the commit path keeps its `add -A`

*Rejected:* a `WorktreeCreate` hook · the clean-only fast-forward at session
start · moving a tier at `SessionStart` · composing at `SessionStart` ·
composing at the commit · splitting the compose pass for a read-only caller ·
deciding from last-fetched state only at `SessionStart` · an unbounded fetch in
a hook · one position line per store · hint wording that tells a `HEAD` diverged
from `live` from a divergence from the remote · a diagnostics paragraph naming
`/gitlore:merge` for a tier whose `live` is ahead of `HEAD` · a status word
carrying more than a position · explicit-path staging in the commit · a refusal
of zero-byte entries at the store root.

**Active recall** — why recall is a skill the agent runs itself, and what a
subagent is told so it can. [active-recall.md](references/active-recall.md)

- **D18** — active recall is a skill the agent runs itself, before starting a
  new task, writing a plan, implementing, writing tests, reviewing or
  dispatching, and on the user's request: no hook serves the bodies, no state
- **D87** — a `SubagentStart` hook gives every subagent except a fork one line
  naming the store and its index, to be read once before a recall unless already
  in context; a Mistral Vibe subagent gets no such hook line (D93)
- **D92** — a recall decides from the index copy in context, and Reads the index
  once where no whole copy is: Claude Code preloads it by default, cut at 200
  lines or 25,000 characters, and not with `CLAUDE_MEMORY_STORES` set; Vibe
  never does

*Rejected:* hook-side injection of the bodies from a request file the agent
writes · a `PreToolUse` deny on the first durable write of an episode · the
store line carried by each dispatch prompt · the whole index injected into every
subagent · a Read of the index before every recall · recall triggered by a token
in a tool result.

**Tiered memory** — D17 is the call; the subsystem's own decisions conclude in
the opening summary of each node, which names its rejected alternatives:
retrieval and routing (D26–D28) in
[tiered-memory.md](references/tiered-memory.md), mounting a tier (D32, D33, D71)
in [tier-mount.md](references/tier-mount.md), composition (D29–D31, D36–D37) in
[index-composition.md](references/index-composition.md), what composition
reports (D34, D35, D57) in
[composition-reports.md](references/composition-reports.md), the authoring-time
sync (D38–D40) in [index-authoring-sync.md](references/index-authoring-sync.md),
the authoring guidance with its invocation and its owner inventory (D47, D48,
D69) in [memory-authoring-guidance.md](references/memory-authoring-guidance.md),
the tier stores (D42, D43) in [tier-stores.md](references/tier-stores.md), the
take order and compose (D77, D78) in
[take-and-compose.md](references/take-and-compose.md), the tier merges (D44) in
[tier-conflicts.md](references/tier-conflicts.md), the repair of an arriving
index and the merged-index gate (D52) in
[tier-arrival-repair.md](references/tier-arrival-repair.md), and the edit that
removes a tier pointer (D66) in
[index-drift-fixes.md](references/index-drift-fixes.md).

- **D17** — FR15: nested tier submodules plus a structurally composed root
  index; a tier's gitlink is what root last composed against

**Design history** — how the design's changelog is kept, and where a retired
decision goes. [design-history.md](references/design-history.md)

- **D72** — git history is the design's changelog: no dated records, a
  design-significant change carries its why in the commit body or the node, and
  an inverted or retired decision is deleted from the index and its node with
  the why in the deleting commit; its number is not reused

*Rejected:* keeping the existing records frozen while writing no new ones ·
splitting `changelog.md` by period to pass the size check · a "retired
decisions" section in `decisions.md`.

**Artifact size** — the byte cap over everything a reader takes in at one go,
and the toolkit check that gates it.
[artifact-size.md](references/artifact-size.md)

- **D73** — the cap is 20000 bytes a file, 10000 for a `SKILL.md`, checked by
  the toolkit's `check-size` over every file git does not ignore; it binds
  scripts, hooks and suites as well as `docs/`

*Rejected:* raising the cap · gating tokens instead of bytes · leaving the rule
a convention with no checker · a separate checker script for the source tree ·
counting only shell files, not python · keeping the line check beside the byte
check.

---

## Rejected Alternatives

Each is named on the *Rejected* line of its decision group above, or of its
delegated node's opening for the install-time and platform surfaces and for
tiered memory, and argued in the node. A decision that is later inverted or
retired is deleted from the index and its node, with its why in the deleting
commit (D72).
