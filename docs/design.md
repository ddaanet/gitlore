# gitlore Design Document

gitlore is a Claude Code plugin that makes Claude's auto-memory versioned,
shared and git-backed. Memory lives in a git submodule inside the project repo,
every memory commit passes a user-approved review gate, and portable facts are
shared across repos through nested *tier* submodules.

This is the living design: what the system does, how it is built, and why it is
built that way. It is kept in the present tense, and git history is its
changelog
([design-history.md](references/design-history.md)).
[decisions.md](decisions.md) is the decisions index: one conclusion line per
decision and every rejected alternative by name, a delegated cluster's being in
its node's opening. `docs/references/` is a graph of nodes, one per mechanism,
each holding the detail behind a section here and the decisions and rejected
alternatives arguing for it. The sections here summarize; read the node before
making a claim about the mechanism it argues. Plans and specs live in `plans/`.

**Created:** 2026-04-11

---

## Functional Requirements

1. Memory files are versioned in git, inside the project repo, as a submodule.
2. Memory is shared across Claude Code sessions on the same project.
3. Every worktree shares one memory trunk (`live`); each checkout sits detached
   at it, so concurrent worktrees never compete for a branch.
4. On the happy path, the agent drives memory commits: it summarizes pending
   memory changes in prose, obtains explicit user confirmation, then commits
   through `gitlore-commit` with the approved summary on stdin, one section per
   store — approving the summary approves the commit *(D70)*. A parent commit
   never commits memory; it records the pointer that script staged *(D58)*.
5. When any divergence is detected (pending commit vs. trunk, or local trunk vs.
   remote), `/gitlore:resolve` performs a semantic merge: a sub-agent with fresh
   context synthesizes the merged content, reviewed by the parent agent — never
   the user *(D49)* — before the merge lands, locally, under a canned message.
   Only `/gitlore:push` publishes *(D86)*.
6. One-command install configures the entire system.
7. After `git clone`, the first `SessionStart` restores working memory
   automatically, the plugin's own install being its only prerequisite. The
   repository's `pre-push` hook is the exception: a hook under `.git/hooks` does
   not travel, a tracked hook source still needs installing in each clone, and
   nothing re-wires either: `SessionStart` reports a clone with no record of the
   gate running, and `/gitlore:install` wires it *(D45, D104)*.
8. Memory is pushed to a dedicated remote repository with double-commit
   semantics — memory `live` is pushed before the parent push on every
   `git push` from a clone whose `pre-push` hook is wired. It is also
   publishable on its own, with no parent push and no `git` command typed by
   hand *(D20)*.
9. Remote creation is provider-agnostic; `gh` CLI is used opportunistically when
   available. Install and add-tier create remotes; no other entry point does
   *(D86)*.
10. **Install-time disclosure (informational).** Before creating the memory
    remote, the user is shown the proposed name, owner, visibility, and a notice
    that memory may contain session context — orientation, not a hard gate.
11. **Per-commit review gate.** Every memory commit *authoring* content requires
    explicit user approval of a prose summary before the commit executes — the
    effective control over what reaches the remote. Merge and take-bookkeeping
    commits are its stated exemption: both sides already passed this gate
    *(D49)*. So is a take's repair of an arriving index, which restructures
    lines upstream already approved and adds no text *(D52)*. So is the commit
    `/gitlore:add-tier` makes to record a mount or a create in a store with no
    unapproved work, whose content follows from the user's request *(D71)*.
12. **Coexistence.** Repos without a memory submodule are unaffected when the
    plugin is present; every hook no-ops silently when it is not registered.
13. **Recovery.** If memory enters a broken state (missing `live`, partial
    merge, locked checkout), tooling surfaces a clear error with recovery
    instructions rather than blocking parent git operations silently.
14. **Transparent per-project redirect.** Memory is redirected into the
    submodule without changing how the user invokes Claude Code — they keep
    typing `claude`, using CC's native auto-memory. The redirect is scoped to
    the project (no effect on other repos' memory) and applied at launch by the
    launcher.
15. **Tiered memory.** Portable facts (user-level, Claude Code platform
    `reference`, durable cross-project `feedback`) are shared across
    participating repos through one or more shared *tier* repos — an
    organization tier, a global tier — surfacing alongside the repo's own
    memory, while `project` facts stay repo-local. Tiers are additive and
    composed, never flattened into a single merged store. *(Mechanism in D17.)*
16. **Active recall.** A memory body the user's prompt never named can be
    fetched into context on demand, at the moments the agent crosses in its own
    work — before starting a new task, writing a plan, implementing, writing
    tests, reviewing or dispatching — and on the user's request. The agent reads
    the index from its context, or Reads it once where none is, selects from it
    and reads the bodies itself, in one batch *(D18, D92)*.

---

## Non-Functional Requirements

1. **No AI on the hot path.** The hook execution chain (pre-push) and the commit
   and push scripts run entirely in shell; the agent is invoked out-of-band for
   commit-summary preparation, conflict resolution, and user interaction.
2. **Noisy failure with actionable instructions.** Hook failures exit 1 with a
   specific skill or command to run — never a generic error. Stderr branches on
   `$CLAUDECODE`: agent-facing text when the agent is present, user-facing text
   (directing them to open Claude Code) otherwise.
3. **Idempotent install.** `/gitlore:install` is safe to re-run after clone, on
   a new machine, or after a partial prior run.
4. **Scripts decide, agent handles language.** Detection and branching logic
   (remote provider, merge state, divergence flavor) lives in shell scripts; the
   agent handles summarization, synthesis and user interaction.
5. **Double-commit semantics.** Memory is published before the parent push
   (`pre-push`), so a push from a clone whose `pre-push` hook is wired leaves
   the parent remote pointing to a memory SHA reachable on the memory remote.
   The gitlink a parent commit records is an ancestor of memory's `live`, and
   floats behind it between commits.
6. **No tracked-file churn on plugin updates.** Hook scripts live in the plugin
   cache, not in the repo. Only stable wiring (a tracked hook source, the
   `.claude/settings.json` flag) is committed.
7. **Works with any git hook system.** A hook manager, a `core.hooksPath`
   directory or plain `.git/hooks/`: the install agent wires it, and a probe
   push proves the result *(D103)*.
8. **Graceful degradation.** If memory is in a broken state, guard clauses
   (`.gitmodules` check, memory submodule init check, hooks-installed check)
   keep parent git operations unblocked.
9. **Two test tiers, split by what each can see.** The bats suites own the edge
   cases and every script's contract; the eval harness owns the **happy paths**,
   driven through the real agent, because the seam between the agent and the
   shell is invisible to bats. The split and the `pass^k` shape are in
   [testing.md](references/testing.md).
10. **The gate is cheap enough to run on every commit.** Not met for a full run,
    which is barely parallel — cutting per-case work is the lever, not `--jobs`.
    The cost is narrowed in two steps rather than one. Four per-recipe gates
    (`lint`, `test-unit`, `test-integration`, `check-distribution`) skip
    outright when their declared inputs are unchanged; beneath them two
    sub-caches — per shell file in `tools/lint-shell.sh`, per suite in
    `tools/run-bats-cached.sh` — narrow a run that does happen to what the
    change reaches, so an edit to one suite or one script costs a fraction of
    the pass. An edit under `scripts/`, `hooks/` or `tests/helpers/` still pays
    the full one, and no full-run measurement postdating the sub-caches is
    recorded. Measurement in [testing.md](references/testing.md).
11. **Overrides.** Confirmation gates described here are defaults; project or
    user instructions (`CLAUDE.md` and equivalents) can relax them, so a user
    who wants auto-commit or auto-push can document the override.
12. **Bounded artifacts.** Every artifact a reader takes in at one go stays
    under 20000 bytes (10000 for a `SKILL.md` hub) — a `docs/` node, a script, a
    hook, a bats suite alike — because the cap rations a context window rather
    than tidying documentation, and the toolkit's `check-size` blocks past it
    (D73). What the count stands in for, the need-time seam a split follows, and
    why the rule outside `docs/` needed a gate are in
    [artifact size](references/artifact-size.md).
13. **The repository is trusted; a url handed over is not given a secret.** A
    repository Claude runs in is already trusted, and so is its user's git
    config: a credential there (a `pushurl`, an `insteadOf`, a hand-run
    `remote set-url`) is theirs, git prints it in every terminal they use, and
    gitlore does not police it, only showing such a url cut where it names one.
    gitlore accepts a url from a person in two places, install's url mode and
    `gitlore-add-tier`, and there a url carrying a secret is refused before git
    takes it (D80). A url or a tier path already tracked in the repository, such
    as a tier's in a `.gitmodules` that `SessionStart` initializes, is the
    repository's, trusted with it: `gitlore_tier_paths` drops a path that reads
    as climbing out of the store, and nothing checks further, such as a symlink
    inside the store.

---

## Architecture

### Memory Submodule

Memory lives at a configurable path inside the project repo, chosen at install
time (default `memory/`, common alternative `.claude/memory/`). The submodule is
always named `gitlore-memory` in `.gitmodules` regardless of its working-tree
path, so `git config --file .gitmodules submodule.gitlore-memory.path` is the
canonical source of truth for the path and no duplicate local config key is
maintained.

### Branch Model

Every gitlore store — the memory submodule and each tier nested inside it — uses
the same model: **`live` is the sole persistent, travelling ref, and the working
tree is checked out detached at `live`'s commit.** No store ever has a named
working branch, so nothing tracks the parent repo's branch names, and git's
one-branch-per-worktree rule never binds — which it would on the memory store,
whose worktrees share one gitdir. A tier is the opposite: each memory worktree
clones it separately, so a named branch would diverge rather than collide.

The gitlink a parent commit records is always an ancestor of memory's `live`, or
`live` itself. A gitlink behind memory's tip is the resting state, recorded by
the next parent commit, so a push refused by divergence is resolved and pushed
again, and no parent commit is ever rewritten to re-pin memory (D46).

The session-start report, the advance after a commit, the two divergence gates
that reduce to one shape (D6, D41), and why the parent's ref layout is no
concern of memory's are in [branch-model.md](references/branch-model.md); the
gitlink invariant is in
[git-hooks.md](references/git-hooks.md).

A store whose remote history was rewritten publishes a rewrite record beside
`live`, and a clone still on the old history is refused at the divergence gate
rather than merged back (D61, D62), and a damaged record is rebuilt from scratch
from the commit-maps at hand (D63); the record, the detection, the manual
crossing and the rebuild are in
[history-rewrites.md](references/history-rewrites.md).

### Configuration

Configuration splits three ways by what has to travel. Tracked state — the
activation flag, the launcher shim and `.envrc`, the tier manifest (D30) —
travels with the repo. The one git-config key, `gitlore.hooksDir`, is per-clone
and machine-local, points at the installed plugin, and is re-pinned every
`SessionStart`, which is what makes it self-healing (D5). No IPC file remains:
the add-tier intent, like the commit summary, travels as stdin to a `bin/` entry
point (D70, D71). Every file and key is in
[configuration.md](references/configuration.md).

### Memory Redirect Launcher

Claude Code's native auto-memory writes to
`${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<sanitized-cwd>/memory/` unless
`autoMemoryDirectory` is set in an honored settings tier. Project settings honor
only an absolute value, fixed at launch, so the redirect is injected at launch
through the `--settings` flag by a thin `claude` shim (D10) — the user keeps
typing `claude`, and memory lands in the submodule. The shim redirects only to
the memory submodule's own path and launches unredirected, with one stderr line
saying why, when `.gitmodules` names anything else (D68). A launch given the
user's own `--settings` passes through unredirected, since Claude Code keeps
only the last one. Shim body, its two placements and the `GITLORE_LAUNCHED`
sentinel that marks a redirected launch:
[memory-redirect.md](references/memory-redirect.md).

### Components

The components divide by who invokes them: the user or the agent reach the
commands and skills, git fires the one git hook, Claude Code fires the rest, and
the two entry points are callable by any of them. What they share is the
NFR1/NFR4 split — the agent writes prose or an intent on stdin, a script does
the git and decides (D7). The full account of each, with the decisions it rests
on, is in
[components.md](references/components.md).

- **Commands** — `/gitlore:install` (one-time setup, main worktree only),
  `/gitlore:add-tier` (mount or create a tier, D32, D71) and
  `/gitlore:index-audit` (store-wide curation, D47).
- **Skills** — `resolve` (D9), `commit` (D19, D70), `push` (D75, D76), `merge`
  (D43, D49, D52), `recall` (D18) and `memory-writing` (D47, D48, D69). Each is
  a skill rather than a command because each has an entry no user types.
- **Claude Code hooks** — `SessionStart` reports and writes no index and moves
  no module (D59, D74, D84), and writes each store's local exclude, which keeps
  a sandbox mask at a store root out of a commit (D89), as install and
  `add-tier` do for the store they create or mount; the rest are single-purpose
  (D15, D21, D31, D51, D60, D87).
- **Git hook and entry points** — `pre-push` publishes each tier then memory;
  `gitlore-commit` is the one commit path (D58, D70, D50) and `gitlore-push` the
  publish script (D16, D20).

### Install-time surfaces

Hook wiring and memory-remote creation are install-time concerns, read when
changing `/gitlore:install` rather than when reasoning about memory itself. The
installing agent wires the repository's `pre-push` hook to the wrapper in the
git common dir (D11) from a contract, and `gitlore-verify-hook` proves it by a
probe push (D103); `SessionStart` wires none (D45) and reports a clone whose
gate has no record of running (D104). The remote inherits name, owner and
visibility from the parent's `origin`, is disclosed before creation (FR10), and
a parent with no remote is a supported local-only end state, as is a memory
store with no remote of its own (D86). The contract and the verifier are in
[installation.md](references/installation.md); the disclosure text and the
per-provider creation methods are in
[memory-remote.md](references/memory-remote.md).

### The Mistral Vibe port

The same plugin installs under Mistral Vibe from the same release snapshot: a
root `plugin.json` rides `dist.include`, and Vibe's native-manifest precedence
over the `.claude-plugin/` marker keeps one tree, one release, both harnesses
(D90). `scripts/vibe/install.sh` pins a clone of the snapshot at
`$VIBE_HOME/plugins/gitlore` and writes once — `gitlore.hooksDir`, the D89 mask
exclude, the D85 store line in `AGENTS.md` — what the Claude Code `SessionStart`
re-pins every session (D91). Vibe preloads no store index, so it reaches context
through the recall skill's first Read (D92), and Vibe's plugin-manifest hooks
never execute, so the hooks ship as foreign hooks in a managed `hooks.toml`
block the install wires — per repository by default, `$VIBE_HOME/hooks.toml`
with `--user` (D93); the D87 subagent store line has no Vibe hook, since a
dispatch is `agents.spawn` and a hook cannot rewrite it (D93). The index-sync
and composition pair runs there as foreign hooks around each watched tool call
(D94), and the plugin-upgrade notice reports a mid-session snapshot change once
through the post-tool context channel (D95); the relay drain (D51) and the
worktree-drift guard (D15) keep no subject — a spawned child's report returns
through Vibe's `agents` namespace, and Vibe has no in-process worktree switch.
The resolve skill's memory-merger runs there as a child spawned by name and
resumed with `agents.send_message` (D96). The platform facts and the capability
ledger are in
[vibe-platform.md](references/vibe-platform.md).

### Workflows

The step lists are in [workflows.md](references/workflows.md): commit (prose
summary, approval, `gitlore-commit`, then the parent commit); push (`pre-push`,
tiers then memory); tier write (rides the commit flow, tier first, under one
summary); publish without a parent push (`/gitlore:push` over `gitlore-push`);
take without publishing (`/gitlore:merge`, tiers first and root last, D49, D77);
resolve, primary when the agent reads a gate's stderr and resolves inline,
fallback when a plain terminal sends the user to Claude Code; clone (the first
`SessionStart` restores settings, `live` and the wrapper); worktree creation
(`SessionStart` adds the memory worktree, detached).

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
[decisions.md](decisions.md), or of its node's opening for the four delegated
clusters, and argued in the `## Rejected alternatives` section that closes the
group's node. A decision that is later inverted or retired is deleted from the
index and its node, with its why in the deleting commit (D72,
[design-history.md](references/design-history.md)).
