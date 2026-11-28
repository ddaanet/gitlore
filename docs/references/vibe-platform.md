# Mistral Vibe platform — decisions D90, D91, D93, D94, D95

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
- The hooks — **D93** the hooks ship as foreign hooks the install wires into
  `hooks.toml` — the repository's `.vibe/hooks.toml` by default,
  `$VIBE_HOME/hooks.toml` with `--user` — because a plugin's own
  `ai.mistral.vibe/hooks.toml` never executes; the D87 subagent store line has
  no Vibe hook, because a dispatch is `agents.spawn`, which a hook cannot
  rewrite
- The index guards — **D94** the index-sync and composition pair ships as three
  thin Vibe foreign hooks around the unchanged Claude Code scripts, one adapter
  shared, and runs per watched tool call instead of per batch
- The upgrade notice — **D95** it ports as a session-keyed marker written by a
  foreign `post_tool` hook that reports a mid-session snapshot change once
  through the post-tool context channel
- The merge dispatch — **D96** the resolve skill's memory-merger runs under Vibe
  as a spawned child, resumed with `agents.send_message`; the node is
  [vibe-merge-dispatch.md](vibe-merge-dispatch.md)

*Rejected:* a `vibe-plugin/` subdirectory beside the Claude tree · a symlink
into the versioned Claude Code plugin cache · a live-checkout install with
`git pull` as the update story · a harness-filtered copy of each skill body
assembled at install · user-wide-only wiring without a per-repo option ·
disabling the per-repo gate on the `--user` hook · removing the other scope's
hook block on every install · the main agent merging inline under Vibe · a Vibe
agent profile for the memory-merger · a per-call worktree-drift check · the
upgrade notice through `systemMessage`.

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
`$VIBE_HOME/hooks.toml` — is what Vibe actually runs. So the guards ship as
scripts the install wires as foreign hooks (D94, D95), each gating on the
install's `gitlore.hooksDir` pin, which both wiring scopes share — that is what
makes `--user` safe: a repo that never ran the install bails silently.

The D87 subagent store line has no Vibe hook. A dispatch on Vibe 3.0.1 is
`agents.spawn`, and a `pre_tool` rewrite of its `message` is inert: the child
receives the text the parent sent. Vibe has no `SubagentStart` and `pre_tool`
offers no additional-context channel, so the dispatch prompt was the only
placement, and it is closed. A dispatch brief that wants recall carries the
store line itself and says to Read `<store>/MEMORY.md` first; the child is its
own session that loads the repository's `AGENTS.md`, where the D85 block names
the store path.

An install writes its own scope's block and leaves the other scope's alone: the
`--user` block may be the one another repository's sessions run on. Both scopes
at once are harmless — the same-named hooks fire once (the project entry in a
trusted folder, the user entry in an untrusted one).

The foreign hook runs under the command sandbox. The first observation said
otherwise: one probe hook's write outside the workdir failed silently while an
in-workdir write succeeded; the reconciled probe set (2026-11-26) finds hook
commands write `/tmp` just fine, and the only area observed closed is the
session-log scratchpad. The reads-and-computes-only shape of the hook scripts is
their own restraint, not a boundary the sandbox enforces. The rest of D87's
Claude Code surface splits: the index-sync, composition and upgrade-notice
guards got subjects (D94, D95); the relay drain and the worktree-drift guard did
not (ledger below), and Vibe's `Edit` is not CC's line-deleting one for the weld
pair.

**D94 — The index guards run per watched tool call, through a shim adapter**

The Claude Code index-sync and composition pair
(`scripts/cc-hooks/index-sync-pre.sh`, `index-sync-post.sh`, `index-compose.sh`)
stays the mechanism unchanged; the Vibe port is the platform adapter around it.
`scripts/vibe-hooks/_shim.sh` is the shared source: a tool-name map (Vibe's
qualified `file_system.write_file`, `file_system.search_replace`,
`file_system.bash` onto the CC `Write`/`Edit`/`Bash` the CC gate selects on) and
an output translation (CC's camel-case `hookSpecificOutput.additionalContext`
onto Vibe's snake_case key on the way out) — the CC scripts keep emitting the
PostToolBatch shape. Three wrappers (`index-sync-pre.sh`, `index-sync-post.sh`,
`index-compose.sh`) read the Vibe payload, resolve the install root from their
own path, and exec the CC script — only `index-sync-pre.sh` maps the tool name,
whose CC gate selects on it.

The install root has to resolve from the wrapper's own path — the CC scripts
root themselves on `CLAUDE_PLUGIN_ROOT`, a variable Vibe does not set, and a
Vibe session nested inside a Claude Code session would leak its own value. The
wrappers unset the leaked variables first and set `CLAUDE_PLUGIN_ROOT` to the
resolved root; the fixed-directory install (D91) is what makes a resolution from
`BASH_SOURCE` honest. The execution shape is where the platform model shows:
Vibe has no batch event, so the pair runs once per watched tool call where
Claude Code ran it once per PostToolBatch — the timing and cost change iteration
2 deferred, and the need is D94. It is faithful to D74 (composition happens only
where the edit happens) because the guards' consume-keys absorb the extra
firings: a call that changed nothing drops its claimed preimage or stamp
silently. `agent_id` is absent from the Vibe payload, and the CC reads'
fall-back to the main-thread key is right for the platform: a Vibe session has
no subagent ids ever, and a dispatched child is its own session that reads the
repository's `AGENTS.md` itself; whether foreign hooks fire inside the child is
unprobed — no probe has observed a child's hook surface — so the main-thread
key's safety under a child is assumed here, not measured. Vibe spawns foreign
hooks in the session cwd, which is the launch cwd throughout (no in-session
worktree switch exists), so the CC scripts' own launch-repo fallback needs no
variable either.

**D95 — The upgrade notice rides the post-tool context channel**

Claude Code's upgrade notice freezes `CLAUDE_PLUGIN_ROOT` at process start and
compares it against `installed_plugins.json` every batch. Vibe exposes neither —
the install is one fixed directory a re-clone replaces in place (D91), and there
is no session-start hook to record what the session started on. So
`scripts/vibe-hooks/plugin-upgrade.sh` keeps the record itself: on its first
watched call it writes the installed snapshot's version into a session-keyed
marker in the memory gitdir (no notice — a change landing before the session's
first watched call reads as the session's start), and on a later call whose
on-disk version differs it reports the mid-session upgrade once and rewrites the
marker. The version read is the install the hook command was baked from, and the
re-clone replaces this very script on disk — the split-version state D21
describes is what makes the comparison live. Markers of ended sessions sweep
after seven days, the same grace CC's nudge reset grants.

The channel is the report's decision, not a detail: probed live (2026-11-26),
Vibe drops `systemMessage` on both tool points and drops a `pre_tool` hook's
`additional_context` outright, while a `post_tool` hook's `additional_context`
reaches the model appended to the tool result. So the notice is a `post_tool`
hook (matching `read_file`, `edit`, `write_file`, `bash`) that emits
`hook_specific_output.additional_context`, and its reader is the model, which
can relay it. The user channel exists only in the snake spelling: the parser
reads `system_message` and shows it as a hook notice the model never sees —
`systemMessage`, the camel spelling CC emits, has no reader at all, so the
shim's translation aliases it (`_vibe_translate_output` in
`scripts/vibe-hooks/_shim.sh`), and a sysmsg-only report — which the guards emit
exactly when their context half is empty — reaches the user alone. D21's rule
holds unchanged: report and never repair; no hook can re-fire Vibe's session
load, so the remedy is only the restart, `vibe -c`. Gates are D93's: the session
cwd from the stdin JSON, the install's `gitlore.hooksDir` pin, the memory
submodule — user-wide wiring stays silent in unwired repos.

## What the port leaves out

The capability ledger for the Vibe install, present tense where the facts are
standing. All skills run; four foreign hooks ship (D93, D94, D95); the gaps are
the session-start and relay machinery Claude Code provides:

- The store index is not preloaded; the first recall reads it and later recalls
  in the session decide from that copy (D92), and the repository's `AGENTS.md`
  names the store's path.
- The D87 store line has no Vibe carrier (D93). The dispatch is `agents.spawn`:
  hooks observe it (`tool_input` `{name, message}`, 2026-11-26) but rewrites are
  inert on it — a spawned child's admitted first message stays what the parent
  sent — and the only hook-expressible act is a deny. The child is its own
  session that loads the repository's `AGENTS.md`, so the D85 line reaches it
  without a hook, and a dispatch brief that needs recall carries the line and
  says to Read the index first.
- The index-sync guards and composition run per watched tool call (D94) —
  preimage stashed before, propagation and composition after, with the same
  consume-keys Claude Code uses; a commit that would leave an index silently
  stale still refuses, naming `gitlore-compose` (D74's belt to the hooks'
  braces).
- The plugin-upgrade notice (D21) runs as a post_tool report (D95): once per
  mid-session snapshot change, through the post-tool context channel.
- The composition relay's drain (D51) has no subject: a spawned child's report
  returns through Vibe's `agents` namespace directly, nothing stages for a
  parent to pick up.
- The worktree-drift guard (D15) has no subject: Vibe has no in-process worktree
  switch. The adjacent Vibe facts are grim and unhookable — a forked session
  lands in a worktree with no materialized submodules, and a session started in
  a worktree would need a session-start warning, the point that does not exist.
- The resolve skill's sub-agent step runs through `agents.spawn` and
  `agents.send_message` (D96). Slash commands are not loaded under Vibe; the
  skills are the entry points.
- A cloned repository without `--recurse-submodules` keeps the store
  unmaterialized; `scripts/vibe/install.sh` refuses it, wiring nothing, until
  `git submodule update --init -- <store>` has checked it out. The clone story
  otherwise belongs to the Claude Code session-start materialization (D59),
  which does not run.

## Rejected alternatives

**Removing the other scope's hook block on every install.** A default install in
repository B deleted the user-wide block that repository A wired with `--user`
and runs on. Both scopes at once are harmless: the same-named hook fires once,
from the project entry in a trusted folder and from the user entry in an
untrusted one, so an install writes its own scope's block and leaves the other
alone (D93).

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

**Keeping the inert rewrite hook for D87.** A `pre_tool` hook matching `task`
that prepends the store line fires on no call under the Unified Harness, where a
dispatch is `agents.spawn` and its rewrite is inert; a wired hook that delivers
nothing reads as a working guarantee (D93).

**A spawn deny-gate for D87.** Denying every `agents.spawn` whose brief lacks
the store line is the one act a hook can express on a dispatch, but it blocks
every unrelated dispatch in a wired repository until its briefs comply, for a
line the child's own `AGENTS.md` already names the path of (D93).

**User-wide-only wiring for the hooks, or dropping the hook's per-repo gate.** A
`--user` block fires in every Vibe session in every folder, so per-repo consent
would vanish or become a machine-wide edit; the user's call cuts the other way —
`--user` exists as an option, the per-repo default stands, and in the user-wired
form the hook's `gitlore.hooksDir` gate is what keeps repos that never ran the
install silent. Shadowing the hook's name is no opt-out either: with the name in
both scopes Vibe 3.0.1 keeps the project entry and drops the user one as a
duplicate (`Duplicate hook name`, probed 2026-11-27), so the shadow changes
nothing in a trusted folder (D93).

**Plugin hooks.toml as the shipping vehicle** is not a rejected alternative kept
open — it was the iteration's first premise, and the probe killed it: the file
parses, the loader resolves it, no harness calls it (D93).

**A per-call worktree-drift check.** The D15 predicate is constant per session
in Vibe (the session cwd never moves), so a check on every watched call costs
per call and can never fire; a `post_agent` check fires once at turn end, too
late to matter. The guard stays a Claude Code workaround (D94).

**The upgrade notice through `systemMessage`.** The direct port of CC's user
channel — probed dead on 3.0.1: dropped on both tool points, nowhere in the
journal. The live post-tool context channel is what the model actually reads
(D95).
