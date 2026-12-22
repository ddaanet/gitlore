# gitlore Design Document

gitlore is a Claude Code plugin that makes Claude's auto-memory versioned,
shared and git-backed. Memory lives in a git submodule inside the project repo,
every memory commit passes a user-approved review gate, and portable facts are
shared across repos through nested *tier* submodules.

This is the living design, in the present tense, with git history as its
changelog ([design-history.md](references/design-history.md)). It is a hub: the
Design Decisions section holds every conclusion and rejected alternative or
names the node opening that does, and each `docs/references/` node the detail
and argument of one mechanism; read the node before making a claim about it.
Plans live in `plans/`.

**Created:** 2026-04-11

---

## Functional Requirements

1. Memory files are versioned in git, inside the project repo, as a submodule.
2. Memory is shared across Claude Code sessions on the same project.
3. Every worktree shares one memory trunk (`live`); each checkout sits detached
   at it, so concurrent worktrees never compete for a branch.
4. On the happy path, the agent drives memory commits: it summarizes pending
   changes in prose, obtains explicit user confirmation, then commits through
   `gitlore-commit`, the approved summary on stdin — approving the summary
   approves the commit *(D70)*. A parent commit never commits memory; it records
   the pointer that script staged *(D58)*.
5. When any divergence is detected (pending commit vs. trunk, or local trunk vs.
   remote), `/gitlore:resolve` performs a semantic merge: a sub-agent with fresh
   context synthesizes the merged content, reviewed by the parent agent — never
   the user *(D49)* — before the merge lands, locally, under a canned message.
   Only `/gitlore:push` publishes *(D86)*.
6. One-command install configures the entire system.
7. After `git clone`, the first `SessionStart` restores working memory
   automatically, the plugin's own install being its only prerequisite. The
   repository's `pre-push` hook is the exception: nothing re-wires it in a new
   clone, `SessionStart` reports a clone with no record of the gate running, and
   `/gitlore:install` wires it *(D45, D104)*.
8. Memory is pushed to a dedicated remote repository with double-commit
   semantics — memory `live` is pushed before the parent push on every
   `git push` from a clone whose `pre-push` hook is wired. It is also
   publishable on its own, with no parent push and no `git` command typed by
   hand *(D20)*.
9. Remote creation is provider-agnostic, using `gh` when available. Install and
   add-tier create remotes; no other entry point does *(D86)*.
10. **Install-time disclosure (informational).** Before creating the memory
    remote, the user is shown the proposed name, owner, visibility, and a notice
    that memory may contain session context — orientation, not a hard gate.
11. **Per-commit review gate.** Every memory commit *authoring* content requires
    explicit user approval of a prose summary before the commit executes — the
    effective control over what reaches the remote. Its stated exemptions add no
    unapproved text: merge and take-bookkeeping commits *(D49)*, a take's repair
    of an arriving index *(D52)*, and the commit `/gitlore:add-tier` makes to
    record a mount or a create in a store with no unapproved work *(D71)*.
12. **Coexistence.** Repos without a memory submodule are unaffected when the
    plugin is present; every hook no-ops silently when it is not registered.
13. **Recovery.** If memory enters a broken state (missing `live`, partial
    merge, locked checkout), tooling surfaces a clear error with recovery
    instructions rather than blocking parent git operations silently.
14. **Transparent per-project redirect.** Memory is redirected into the
    submodule without changing how the user invokes Claude Code: they keep
    typing `claude`, with CC's native auto-memory. The redirect is scoped to the
    project and applied at launch.
15. **Tiered memory.** Portable facts (user-level, Claude Code platform
    `reference`, durable cross-project `feedback`) are shared across
    participating repos through one or more shared *tier* repos — an
    organization tier, a global tier — surfacing alongside the repo's own
    memory, while `project` facts stay repo-local. Tiers are additive and
    composed, never flattened into a single merged store *(D17)*.
16. **Active recall.** A memory body the user's prompt never named can be
    fetched into context on demand, at the moments the agent crosses in its own
    work (a new task, a plan, implementing, tests, a review, a dispatch) and on
    request: the agent selects from the index and reads the bodies in one batch
    *(D18, D92)*.

---

## Non-Functional Requirements

1. **No AI on the hot path.** The hook execution chain (pre-push) and the commit
   and push scripts run entirely in shell; the agent is invoked out-of-band for
   commit-summary preparation, conflict resolution, and user interaction.
2. **Noisy failure with actionable instructions.** Hook failures exit 1 naming a
   specific skill or command, never a generic error; stderr is agent-facing when
   `$CLAUDECODE` is set, else it directs the user to Claude Code.
3. **Idempotent install.** `/gitlore:install` is safe to re-run after clone, on
   a new machine, or after a partial prior run.
4. **Scripts decide, agent handles language.** Detection and branching logic
   lives in shell scripts; the agent handles summarization, synthesis and user
   interaction *(D7)*.
5. **Double-commit semantics.** Memory is published before the parent push
   (`pre-push`), so a push from a clone whose `pre-push` hook is wired leaves
   the parent remote pointing to a memory SHA reachable on the memory remote.
   The gitlink a parent commit records is an ancestor of memory's `live`, and
   floats behind it between commits *(D46)*.
6. **No tracked-file churn on plugin updates.** Hook scripts live in the plugin
   cache, not in the repo. Only stable wiring (a tracked hook source, the
   `.claude/settings.json` flag) is committed.
7. **Works with any git hook system.** A hook manager, a `core.hooksPath`
   directory or plain `.git/hooks/`: the install agent wires it, and a probe
   push proves the result *(D103)*.
8. **Graceful degradation.** If memory is broken, guard clauses (`.gitmodules`,
   submodule init, hooks installed) keep parent git operations unblocked.
9. **Two test tiers, split by what each can see.** The bats suites own the edge
   cases and every script's contract; the eval harness owns the **happy paths**,
   driven through the real agent ([testing.md](references/testing.md)).
10. **The gate is cheap enough to run on every commit.** Not met for a full run;
    the lever is cutting per-case work, not `--jobs`, and per-recipe gates with
    per-file and per-suite sub-caches narrow a run to what a change reaches
    ([testing.md](references/testing.md)).
11. **Overrides.** Confirmation gates here are defaults; project or user
    instructions (`CLAUDE.md` and equivalents) can relax them, for auto-commit
    or auto-push.
12. **Bounded artifacts.** Every artifact a reader takes in at one go stays
    under 20000 bytes (10000 for a `SKILL.md` hub), and the toolkit's
    `check-size` blocks past it
    *(D73, [artifact-size.md](references/artifact-size.md))*.
13. **The repository is trusted; a url handed over is not given a secret.** The
    repository and its user's git config are trusted as they stand; a url a
    person hands to install or `gitlore-add-tier` is refused if it carries a
    secret *(D80, [memory-remote.md](references/memory-remote.md))*.

---

## Architecture

### Memory Submodule

Memory sits at an install-time path (default `memory/`, or `.claude/memory/`) in
a submodule always named `gitlore-memory`, whose `.gitmodules` path records
where.

### Branch Model

Every store, memory and each tier in it, sits detached at `live`, its one
travelling ref (D1, D41); a parent commit records `live` or an ancestor (D46); a
rewritten store refuses a clone on the old history (D61–D63).
[branch-model.md](references/branch-model.md)

### Configuration

Tracked state travels; `gitlore.hooksDir`, the one config key, is per-clone and
re-pinned every `SessionStart` (D5); an intent or a summary is stdin to a `bin/`
entry point (D70, D71). [configuration.md](references/configuration.md)

### Memory Redirect Launcher

Project settings honor only an absolute `autoMemoryDirectory` fixed at launch,
so a `claude` shim injects the memory submodule's own path through `--settings`
(D10, D68). [memory-redirect.md](references/memory-redirect.md)

### Components

The user or agent runs commands and skills, git fires `pre-push`, Claude Code
the other hooks; the agent writes prose or an intent on stdin to a `bin/` entry
point, and a script does the git and decides (D7).
[components.md](references/components.md),
[workflows.md](references/workflows.md)

### Install-time surfaces

Install wires `pre-push` from a contract and a probe push proves it;
`SessionStart` wires nothing (D11, D45, D103, D104). The memory remote takes the
parent `origin`'s owner and visibility and is named `<parent>-memory`, disclosed
first (FR10); no remote is a supported end state (D86).
[installation.md](references/installation.md),
[memory-remote.md](references/memory-remote.md)

### The Mistral Vibe port

One release snapshot installs under Mistral Vibe too, its root `plugin.json`
outranking the `.claude-plugin/` marker (D90); an install script writes once
what `SessionStart` re-pins (D91), and hooks ship as foreign hooks (D93–D95).
[vibe-platform.md](references/vibe-platform.md),
[vibe-merge-dispatch.md](references/vibe-merge-dispatch.md) (D96)

---

## Design Decisions

One conclusion line per decision, grouped by the node that argues it, each
group's rejected alternatives named under it. Read the section whole before
weighing a new decision.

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
unresolvable pin (D79, D106, D107) in
[unresolvable-pin.md](references/unresolvable-pin.md) and the abort (D81) in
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
  inverted or retired decision is deleted from the hub and its node, its why in
  the deleting commit, and its number is not reused

*Rejected:* keeping the existing records frozen while writing no new ones ·
splitting `changelog.md` by period to pass the size check · a "retired
decisions" section in the hub.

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
retired is deleted from this document and its node, with its why in the deleting
commit (D72).
