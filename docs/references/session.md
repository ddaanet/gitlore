# Session and hook wiring

What every `SessionStart` does. The decisions that argue for that shape (D14,
D59, D74, D83, D84, D98) are in [session-decisions.md](session-decisions.md),
and D89 in [store-exclude.md](store-exclude.md). The hook wrapper files gitlore
writes into the git common dir, and the decisions about where they live and how
they are anchored (D5, D11), are in [hook-wrappers.md](hook-wrappers.md). The
mid-session plugin-upgrade notice (D21) has its own node,
[plugin-upgrade-notice.md](plugin-upgrade-notice.md). The install command that
wires them is in
[installation.md](installation.md).

---

## The Session

Everything install wires is re-pinned, re-emitted or re-run at the start of
every session, except the repository's own `pre-push` hook: `SessionStart` runs
no command the clone supplies, so it neither wires nor runs that hook (D45, in
[installation.md](installation.md)).

**`SessionStart`.** Guards: if `gitlore.enabled` is not `true`, or `.gitmodules`
has no memory submodule entry, no-op.

1. **Launcher guard.** If `GITLORE_LAUNCHED` is unset, the session was started
   with a plain `claude` — memory is *not* redirected and will strand in the
   default directory. Say so on `systemMessage`, naming the fix (`direnv allow`,
   or the global shim on a machine without direnv). Nothing is written to any
   settings file; a value written there would not redirect until the next launch
   (D10). Redirected or not, `report_stray_memory`
   (`scripts/lib/session-diagnostics.sh`) then looks at the default directory
   itself: see
   [Files in the default directory](#files-in-the-default-directory).
   `report_stale_launcher_shims` (same file) reports this repository's
   `.gitlore/bin/claude` and the global shim when either differs from
   `scripts/install/launcher-shim`, with the `cp` command that copies the
   plugin's over it, and rewrites neither: the per-repo shim is a tracked file,
   and teammates on other plugin versions would overwrite one another's. The
   shim's own "real claude not found" failure names the same repair, since a
   broken shim starts no session to report itself.
2. **Re-pin the plugin-path key** `gitlore.hooksDir`, so a plugin upgrade heals
   itself.
3. **Emit the wrapper** `gitlore-pre-push` into the git common dir, and delete
   the `gitlore-pre-commit` stub an earlier install left there, once no
   `pre-commit` hook names it. The emission is idempotent and worktree-agnostic
   (D11, in [hook-wrappers.md](hook-wrappers.md)); the stub check reads the hook
   of the worktree the session runs in. With no `gitlore.hookVerified` in the
   clone's config, both channels then say there is no record that the `pre-push`
   gate has run (D104, in [installation.md](installation.md)).
4. **Materialize the store.** Initialize the submodule if needed; add a memory
   worktree for a linked parent worktree; create local `live` from the
   checked-out gitlink (HEAD) after a clone without `--recurse-submodules`,
   since the branch model references `live` as a local ref — never from
   `origin/live`, which may be ahead of the gitlink (D59).
5. **Report where memory stands.** The retired store gate's `pre-commit` wrapper
   is removed from the memory store and each checked-out tier (D70).
   `report_memory_position` reads where it sits against the authority's `live`,
   the remote's or else its own, for the position line (D84). It moves nothing,
   detaches nothing and is never fatal; the pass continues whatever it reports.
6. **Repair a missing root index.** A store with no `MEMORY.md` — an install
   seeded from an auto-memory dir that existed but held nothing committed an
   empty tree — gets the `# Memory Index` scaffold written back as an
   uncommitted file, so it lands in the next FR11 commit under review rather
   than in a commit of its own, and `systemMessage` says so. Every step below
   assumes the file exists: composition places tier lines into it, a merge
   continuation stages it, and the dangling report reads pointers out of it.
7. **Report the tiers.** A tier that is not checked out is cloned at the commit
   the memory store's index records. A tier holding an unfinished merge is left
   as it is and named. Every other mounted tier stays on the commit it is on,
   its remote `live` is fetched read-only, bounded by `GITLORE_FETCH_TIMEOUT`
   (D83), and its position against the authority's `live` joins the position
   line (D84, [session-decisions.md](session-decisions.md)), with any recorded
   commit no repository holds reported on its own
   ([unresolvable-pin.md](unresolvable-pin.md)). A tier advances only through
   `/gitlore:merge` or `/gitlore:push` (D43). An unfetchable tier is reported by
   name, never silently skipped, because a tier that stops talking to its remote
   looks exactly like one with nothing to say. Once the tiers stand,
   `gitlore_exclude_masks` (`scripts/lib/mask-exclude.sh`) writes the
   sandbox-mask block into the local exclude file of memory and of each tier its
   `.gitmodules` mounts and that is checked out, a tier this step cloned
   included (D89, in [store-exclude.md](store-exclude.md)). The file is the one
   `git -C <store> rev-parse --git-path info/exclude` prints; the block is a
   marker line, `/.*`, and `!/.gitlore-tiers`, `!/.gitmodules`, `!/.gitignore`,
   `!/.gitattributes`, in that order. A file that holds the marker line is left
   as it is; otherwise the block is appended after the lines already there, a
   newline first when the last of them has none, and a missing `info/` is
   created. A store whose exclude cannot be read or written is left, silently,
   and the session goes on. Install writes the same block into the memory store
   it creates and `add-tier` into the tier it creates or mounts, so a store made
   mid-session has it before a later commit in it.
8. **Report the store's diagnostics** and write no index (D74, in
   [session-decisions.md](session-decisions.md)): the rule problems of the
   indexes, a pending compose, then the dangling-pointer report (D34), which
   runs on every store.
9. **Drain this session's relay reports, then sweep by age.** A hook firing
   inside a subagent reports only to that subagent, so it writes its report to a
   file keyed by session and agent (D51, [cc-platform.md](cc-platform.md)). This
   folds in every report addressed to *this* session that no parent-side batch
   collected, framed with the agent that staged it — `compact` and `resume` keep
   the session id and fire no batch of their own, so this pass delivers at the
   resume itself rather than leaving a waiting report to the session's next
   batch. The sweep then removes every relay file older than seven days
   regardless of session, temps included: a report addressed to a session that
   ended is undeliverable, so it goes by age rather than into a stranger's
   session. No earlier step ends the pass, so a resume or compaction of the same
   session always collects what is waiting.
10. **Emit the standing orientation** on `additionalContext`: the
   two-sentence commit protocol (FR11, D70), the memory store's absolute path
   (D85) and, when tiers are mounted, one routing sentence (a portable fact goes
   in the tier's directory, its index line in the root index) followed by the
   active tiers' own routing descriptions (D28).

**Worktree creation — handled by `SessionStart`, not a `WorktreeCreate` hook.**
Memory-worktree setup for a new worktree happens lazily at the next
`SessionStart` in that worktree:

```sh
git -C <main-repo>/.git/modules/gitlore-memory worktree add --detach <worktree-path>/<memory-rel-path> live
```

This is uniform across every way a worktree comes into being:

- **`claude --worktree <name>`** — starts a *new session* in the new worktree,
  so `SessionStart` fires there with `cwd` = the worktree path (verified, CC
  2.1.150).
- **Manual `git worktree add`** — next `SessionStart` in that worktree handles
  it.
- **Claude Desktop's worktree button** — does not fire `WorktreeCreate` at all
  (CC #57209), but a session still starts there, so `SessionStart` covers it.

Lazy creation is correct: with no session there is no auto-memory being written,
so there is nothing to set up until the first session needs it.

The wrapper paths being gitlink-aware (D11, in
[hook-wrappers.md](hook-wrappers.md)) is what makes this *reachable* in a linked
worktree: a literal `.git/gitlore-*` aborts `emit-wrappers` under `set -e`
before step 4 runs, and blocks committing in the worktree outright.

> **Why not a `WorktreeCreate` hook.** Verified against CC 2.1.150
> (`claude-code-guide`, 2026-05-25): it is an **override** hook that fires
> *before* the worktree exists and must create it, printing only its path (extra
> stdout hangs CC, #27467). Its stdin carries no worktree path and no branch, it
> does not fire for Desktop-created worktrees, and there is no post-creation
> hook (#27744). Registering it would hijack worktree placement for zero benefit
> over the `SessionStart` path.

**`WorktreeRemove`** (advisory — cannot block). Input provides `worktree_path`
only (verified CC 2.1.150 — no branch field). A non-zero exit logs a warning but
cannot stop the removal. Guard: no-op if `.gitmodules` has no memory submodule
entry.

1. Derive the memory submodule worktree path as
   `<worktree_path>/<memory-rel-path>`. If it is not a registered memory
   worktree (e.g. no session ever ran there, or an ephemeral subagent worktree),
   no-op. Otherwise
   `git -C <memory-gitdir> worktree remove <memory-submodule-worktree-path>`
   (prune if the directory is already gone). On failure (locked, uncommitted
   changes), emit a warning; never block parent worktree removal.
2. Nothing else is removed. CC leaves the parent branch in place on worktree
   removal (verified 2.1.150, #28422, #38287), and memory carries no named
   branch of its own; `live` is shared and survives. Gitlore never touches
   parent branches.

**`PostToolBatch` — the plugin-upgrade notice.** `plugin-upgrade-batch.sh`
compares the plugin root this session froze at against what the install record
says is installed for this repo, and reports a mid-session upgrade once per
episode. It reports and never repairs; see D21 in
[plugin-upgrade-notice.md](plugin-upgrade-notice.md).

**`SessionStart(startup|clear|compact)` — the nudge reset.** `nudge-reset.sh`
re-arms the once-per-episode notices (index byte budget, plugin upgrade, missing
root index). Each marker claims "this session has already been told", and these
three sources end or condense the context that claim rests on. It sits in its
own matcher group of `hooks.json`, so the script never runs on `resume` or
`fork`, which keep the conversation and the notices in it; see D21 in
[plugin-upgrade-notice.md](plugin-upgrade-notice.md).

**`PostToolUse(EnterWorktree|ExitWorktree)` — the drift guard.**
`worktree-drift.sh` warns when an in-process worktree switch has moved the
session's cwd away from the repo whose memory is redirected. See D15.

## Files in the default directory

Claude Code's default memory directory,
`${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<encoded>/memory/`, collects facts
whenever a session runs without the redirect, and install leaves its migration
stub there ([installation.md](installation.md)). `SessionStart` counts the files
in it, at any depth, other than hidden ones and an untouched stub: facts with no
stub, files beside one, and a stub whose text was added to or changed. Either
wording releases have written counts as untouched. With one or more, the user
gets the count and the path, and the agent gets the path and the acts: offer a
review, hold each fact against `memory-writing`, write those that pass into the
store, and remove only the files the user agrees to remove. A directory that is
missing, empty or holds only the untouched stub says nothing. The hook reads the
directory and never writes to it (D98,
[session-decisions.md](session-decisions.md)).

Claude Code (read in the 2.1.336 bundle) keys the default on a root that is not
a linked worktree, a submodule's own checkout included, on that root itself. On
a linked worktree it keys on the common dir's parent when the common dir is
named `.git`, and on the common dir itself, physical path, when it has any other
name (a worktree of a bare repo, or of a repo that is itself a submodule). A
fact stranded from any worktree of a repo is therefore in one directory, and a
session in any of them reports it.

A directory that resolves into this repo's memory store or a tier mounted in it
holds live facts and says nothing, from the main worktree and a linked one
alike: its physical git common dir is the store's, `modules/gitlore-memory`
under the parent's common dir, or sits under that. A link into any other
repository, a dotfiles repo for one, is still reported.

## What a module reports

`SessionStart` moves no module (D59). A module is the memory store or a tier. It
clones one that is not materialized, at the commit memory records
(`submodule update --init`, so "clone the repo and run claude" works), fetches
read-only, once, under a timeout (`GITLORE_FETCH_TIMEOUT` seconds, default 5;
D83), and reports; every report names a command that works when followed, and
nothing is fixed silently. A store is detached; one attached to a branch breaks
a precondition that install and the mount establish and gets no handling. A
missing local `live` is normal on a fresh clone. SessionStart makes memory's
from `HEAD`; a tier's is not made there, and the tier reads as `live` at `HEAD`
until a push, a memory commit or `/gitlore:resolve` makes it.

| State | Report |
|---|---|
| Not materialized | Cloned at its recorded commit; a failed checkout is named, and the agent is told the tier's facts are unavailable and its root lines stay |
| Mid-merge | Tier: its notice alone, naming `/gitlore:resolve` and the hand abort `git -C <tier> merge --abort`, which the next run answers by preparing the merge again while the divergence stands. Memory: the command that lands the prepared merge and the one that aborts it, `resolve.sh continue-after-merge` and `abort-merge`; a merge with no `MERGE_HEAD`, or a state file without its briefing, names `abort-merge` and `/gitlore:resolve`, the repair command; a state file that is not a JSON object is named unreadable to the agent |
| Recorded commit no repository holds | The unresolvable-pin report ([unresolvable-pin.md](unresolvable-pin.md)) |
| Local against the authority's `live` | The position line below |
| Root's tier lines would change in a compose pass | The pending report, `gitlore-compose`; a tier off its pin is refused in it, naming `/gitlore:merge`, or yielded where that take refuses for uncommitted changes |
| A tier's index holds a line root does not | The orphan report, reported and never refused |

A prepared merge moved `HEAD` onto its authority, so a position read would
describe the preparation: a mid-merge module reports the notice alone. While
memory is mid-merge the position line lists the tiers and names no command, so
nothing beside the notice says to push or take.

### The position

After a successful fetch, each module compares what it holds locally, `HEAD` and
local `live`, with the authority's `live`, not with the pin. The authority is
the remote's `live` when the fetch brought it, and local `live` where there is
no remote or the remote has no `live` yet. The table stands against local `live`
too, memory and tier alike (`gitlore_module_position`). A store whose fetch
failed gets no position: the line lists it `unreachable`.

| Local against the authority's `live` | Word in the line | Command |
|---|---|---|
| Strictly behind | `N behind` | `/gitlore:merge`, which fast-forwards and needs no push |
| Strictly ahead | `N ahead` | `/gitlore:push` |
| Diverged | `diverged` | `/gitlore:push`, which reconciles and publishes; a rewritten history instead leaves the store out of the line and names the crossing script ([history-rewrites.md](history-rewrites.md)) |
| `HEAD` forked from local `live` | `diverged` | `/gitlore:push`, which prepares the merge, whatever the authority and with or without a remote |
| In sync | `in sync` | none |

When local `live` is itself the authority and `HEAD` is behind it, the store
reads `N behind` and the line names `/gitlore:merge`, counting what `HEAD`
lacks; a dirty memory store is listed the same way, and says only that it is
dirty beside the line, since a take will not move a dirty `HEAD`.

A failed fetch keeps its could-not-fetch message, with git's reason, ahead of
the position line, on the user channel only because git's stderr can carry a
hint an agent takes as an instruction; for memory, the agent's sentence names
the file that holds git's output. A fetch that outlives the timeout is killed
and its message says `timed out after <n>s` in place of git's reason: memory's
on both channels, since the text holds nothing of git's, a tier's on the user
channel. The store is listed `unreachable` in the line in place of its local
position. No remote adds no message.

The pin takes no part: a parent `git pull` over unpublished memory reads as
diverged, and over none as behind. Being ahead of the pin says nothing, so
memory published before the parent commit that records it reads as in sync.
