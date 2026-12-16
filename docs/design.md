# gitlore Design Document

gitlore is a Claude Code plugin that makes Claude's auto-memory versioned,
shared and git-backed. Memory lives in a git submodule inside the project repo,
every memory commit passes a user-approved review gate, and portable facts are
shared across repos through nested *tier* submodules.

This is the living design, in the present tense, with git history as its
changelog ([design-history.md](references/design-history.md)). It is a hub:
[decisions.md](decisions.md) holds every conclusion and rejected alternative or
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

Every conclusion, grouped by the node that argues it, with the rejected
alternatives named under each group, is in [decisions.md](decisions.md), or in
the opening of the node a delegated cluster names there. That file is the one to
read whole before weighing a new decision; the argument is one hop further, in
the node.

---

## Rejected Alternatives

Named on the *Rejected* line of each decision group in
[decisions.md](decisions.md), or of its node's opening for a delegated cluster,
and argued in the `## Rejected alternatives` section that closes the group's
node. A decision that is later inverted or retired is deleted from the index and
its node, with its why in the deleting commit (D72,
[design-history.md](references/design-history.md)).
