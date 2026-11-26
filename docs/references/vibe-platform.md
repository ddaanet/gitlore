# Mistral Vibe platform — decisions D90, D91, D93

What the plugin ships under Mistral Vibe and how it installs there. Gitlore runs
under two harnesses from one source: Claude Code loads the `.claude-plugin/`
manifest, Mistral Vibe loads the Agent Plugins 1.0 manifest at the repo root,
and the Release step produces one `dist-vX.Y.Z` snapshot that both consume. Read
this node while changing what the Vibe tree ships, the Vibe install step, or a
Mistral Vibe platform workaround; the platform behaviours are verified against
the installed Vibe source 1.x and `claude plugin validate --strict`
(2026-11-25).

- The shipped tree — **D90** the Vibe plugin ships from the dist tree the Claude
  Code plugin ships from: a root `plugin.json` rides `dist.include` into each
  release snapshot, and Vibe's native-manifest precedence over a Claude-format
  marker keeps one tree, one release, both harnesses
- The install — **D91** the Vibe install pins a clone of the release snapshot at
  a fixed directory under `$VIBE_HOME` and writes once, into the repository,
  what the Claude Code `SessionStart` re-pins every session
- The hooks — **D93** the D87 subagent store line ships as a foreign `pre_tool`
  hook the install wires into `hooks.toml` — the repository's `.vibe/hooks.toml`
  by default, `$VIBE_HOME/hooks.toml` with `--user` — because a plugin's own
  `ai.mistral.vibe/hooks.toml` never executes

*Rejected:* a `vibe-plugin/` subdirectory beside the Claude tree · a symlink
into the versioned Claude Code plugin cache · a live-checkout install with
`git pull` as the update story · a harness-filtered copy of each skill body
assembled at install · user-wide-only wiring without a per-repo option ·
disabling the per-repo gate on the `--user` hook.

---

**D90 — One dist tree ships both harnesses**

Mistral Vibe discovers plugins as directories under a plugins root and
identifies the format by marker. A directory showing markers for two or more
foreign formats is refused as ambiguous, but a **native** Agent Plugins 1.0
manifest at the root (`plugin.json` with the exact schema URL) takes precedence
over a single Claude Code marker (`.claude-plugin/plugin.json`) in the same
tree, and the validator tolerates the surrounding checkout files — probed
against the installed Vibe source and `claude plugin validate --strict` on this
checkout. So the repo root itself is the native Vibe tree: `plugin.json` carries
only the fields the schema allows, the `ai.mistral.vibe` extension gates later
Vibe-only components (hooks, knowledge, agents), and a `dist.include` line ships
it. The dist tree then holds both markers, each harness preferencing its own,
and the constraints line up: `dist.include` forbids a gitlink, which is exactly
why the Anthropic plugin directory wants a dist branch at all.

One source, one release: the skills are body files with harness-neutral rules,
not per-tree ports. Where the harnesses differ on how a skill reaches its entry
points, the body names both mechanisms — Claude Code puts every installed
plugin's `bin/` entries on PATH, Mistral Vibe prints a base-directory line under
every loaded skill, so the entry point is `$<base>/../../bin/…` — and the
shipping copy has no `CLAUDE_PLUGIN_ROOT` clause left. What the harnesses differ
on beyond that (a session-start event, the `Edit` tool, hook events) is a
platform difference a skill body cannot paper over; those are in the capability
ledger below, not in the bodies.

**D91 — The install pins a clone of the release snapshot**

`scripts/vibe/install.sh` installs at `$VIBE_HOME/plugins/gitlore` (default
`~/.vibe/plugins/gitlore`): a bootstrap step clones the newest release from
`GITLORE_VIBE_ORIGIN` (default the running copy's origin), and an update takes
`--tag dist-vX.Y.Z`, fetches it and checks it out detached. One private
configuration variable and one fixed directory name make the installed path
stable; whatever sits inside is a snapshot, and `.git/` is ignored in Vibe's
plugin digests, so an installed directory may be a git clone.

A live checkout was overruled: sessions work in gitlore itself in parallel, and
a synced install directory breaks that isolation — the tree moves under a
running session. Its `git pull` update story also races an in-flight session's
loaded skill text, and it would pin the install to every user's own checkout
layout. A symlink into the Claude Code plugin cache
(`~/.claude/plugins/cache/ …/<version>`) is what replaced this and it dangles on
every update, since the cache directory is versioned and pruned. Vendoring the
skills into a consumer's own Vibe plugin forks the maintained copy — carrying
this install is the fix the consumer asked for.

Vibe has no session-start event and no launcher, so install writes once, into
the repository, what Claude Code re-pins every session: `gitlore.hooksDir`
pinned at the installed snapshot's `scripts/git-hooks` (D5), the D89 mask block
into every store's local exclude, and the D85 store line into a managed
`AGENTS.md` block, with the store path **relative to the repository root** — a
tracked absolute path would be machine-local, and the session's working
directory is the repository root. The block is replaced on re-run rather than
accreted, and an existing `AGENTS.md` keeps its other lines. Install refuses a
linked worktree by name, wires nothing in a repository without a registered
memory submodule, and tells the session to `/reload-plugins` to pick the plugin
up.

**D93 — The hooks are foreign hooks the install wires, not plugin components**

A plugin's `ai.mistral.vibe/hooks.toml` is parsed into the session snapshot and
then never executed: `core_plugins` (Vibe 3.0.1, verified 2026-11-25 by probing
a loaded plugin whose `hooks.toml` bound nothing while all its skills loaded)
withholds tool groups and hook bindings from Core, "Core calls what it
advertises, and neither has an execution adapter yet". A foreign `hooks.toml` —
the project's `.vibe/hooks.toml` (trusted folder) or the user's
`$VIBE_HOME/hooks.toml` — is what Vibe actually runs. So the D87 subagent store
line ships as one script wired by install as a `pre_tool` hook matching `task`;
`scripts/vibe-hooks/subagent-store-line.sh` reads the session cwd from the stdin
JSON, gates on the install's `gitlore.hooksDir` pin (shared by both wiring
scopes, which is what makes `--user` safe — a repo that never ran the install
bails silently), and prepends the D87 line to the task prompt by rewriting
`tool_input`.

The scope is wide because the wire is narrow: `pre_tool` offers no
additional-context channel, and Vibe has nothing like `SubagentStart`, so
shaping the dispatch prompt is the only way a subagent learns the store at its
start — the placement D87 rejects under Claude Code, forced by the platform here
rather than chosen. The rewrite preserves the prompt's other `tool_input`
fields, and a prompt that already opens with the line is left alone (a nested
dispatch re-fires the hook once per level; a stale second block from an old
wiring would compose twice — the bail absorbs it and the install removes the
block from the other scope on every run, so one wiring is what's left).

The foreign hook runs under the command sandbox: a probe hook writing outside
the workdir failed silently while in-workdir writes succeeded, so the hook reads
and computes only and drives no state after the rewrite. The rest of D87's
Claude Code surface has no Vibe subject: no batch event for the composition
relay, no in-process worktree switch for the drift guard, and Vibe's `Edit` is
not CC's line-deleting one for the weld pair.

## What the port leaves out

The capability ledger for a skills-plus-one-hook Vibe install, present tense
where the facts are standing. All skills run; the gaps are the session-start and
mid-session machinery Claude Code provides (D93 carries the one hook that does
ship):

- The store index is not preloaded; the first recall reads it and later recalls
  in the session decide from that copy (D92), and the repository's `AGENTS.md`
  names the store's path.
- The D87 store line reaches the legacy harness's `task` dispatches through the
  wired hook (D93); in the Unified Harness the dispatch is `agents.spawn` and
  the spawned child is its own session that loads the repository's `AGENTS.md` —
  the D85 line reaches it without a hook (observed live, 2026-11-25). Probes
  away from a task dispatch that loads no `AGENTS.md` would need a matcher
  extension; none is known.
- Index composition runs only where D74's other writers run: an explicit
  compose, a mount, a take. The post-tool-batch relay (D51) has no subject — no
  batch event — so a commit that would leave an index silently stale refuses
  instead, naming `gitlore-compose`.
- The worktree-drift guard (D15) has no subject: Vibe has no in-process worktree
  switch.
- The resolve skill's sub-agent step runs through Vibe's `task` dispatch; probed
  against the plugin hooks, not yet against a live dispatch.
- A cloned repository without `--recurse-submodules` keeps the store
  unmaterialized until the install step wires it; the clone story otherwise
  belongs to the Claude Code session-start materialization (D59), which does not
  run.

## Rejected alternatives

**A `vibe-plugin/` subdirectory beside the Claude tree.** A second tracked tree
kept in lockstep with `skills/` by hand — the drift between two co-maintained
versions of one fact that the examine-evidence rule exists to break. The
native-precedence probe removed the only reason for it (D90).

**A symlink into the versioned Claude Code plugin cache.** The path the consumer
docs shipped before this decision: every plugin update left the link pointing at
a stale or pruned `~/.claude/plugins/cache/…/<version>`, and the stable path the
brief asked for did not exist (D91).

**A live-checkout install with `git pull` as the update story.** A synced
checkout breaks isolation between parallel sessions working in gitlore itself,
and an update racing an in-flight session changes the skill text it loaded
(D91).

**A harness-filtered copy of each skill body, assembled at install.** The port
drafted a `skills-vibe/` tree for everything the harnesses differ on. The copy
meant every skill edit lands twice or drifts; the harness-neutral body with an
entry clause naming both mechanisms carries the same load in one file (D90).

**User-wide-only wiring for the hooks, or dropping the hook's per-repo gate.** A
`--user` block fires in every Vibe session in every folder, so per-repo consent
would vanish or become a machine-wide edit; the user's call cuts the other way —
`--user` exists as an option, the per-repo default stands, and in the user-wired
form the hook's `gitlore.hooksDir` gate is what keeps repos that never ran the
install silent. Shadowing the hook's name is no opt-out either: a same-named
user entry wins over the project one — probed 2026-11-25, with the name in both
scopes only the user hook fired — so a user-side shadow removes the hook from
every repo at once (D93).

**Plugin hooks.toml as the shipping vehicle** is not a rejected alternative kept
open — it was the iteration's first premise, and the probe killed it: the file
parses, the loader resolves it, no harness calls it (D93).
