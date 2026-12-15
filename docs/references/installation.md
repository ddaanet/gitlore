# Installation and launch mechanism

The literal setup detail `design.md`'s Architecture points at — the install
command's own steps — followed by the decisions that argue for that shape (D45,
D85, D103, D104). Motivation stays in `design.md`; this file is what you need
while installing or debugging an install, or while proposing a change to how any
of it is wired. The memory remote the install creates is in
[memory-remote.md](memory-remote.md). The launcher shim and its two placements
are in [memory-redirect.md](memory-redirect.md); the hook wrapper files are in
[hook-wrappers.md](hook-wrappers.md), and what every `SessionStart` does is in
[session.md](session.md).

- **D45** — `SessionStart` runs no command the repository supplies and wires no
  hook of the repository's
- **D85** — a skill or command that runs a command on the memory store, or opens
  a file in it, takes the store's path from the session-start line, which names
  it absolute every session, or from the subagent-start line in a subagent
  (D87); prose naming the default location keeps `memory/`
- **D103** — the install agent wires the repository's `pre-push` hook from a
  contract, and `gitlore-verify-hook` verifies the outcome by a probe push
- **D104** — the gate and the verifier record in the clone's config that the
  gate has been seen to run, and `SessionStart` reports a clone with no record

*Rejected:* a strictly non-empty initial commit · a separate
`gitlore.memoryPath` config key · running a setup command the repository names
at session start · running a hook manager's installer at session start ·
per-manager wiring scripts · refusing by an `exec` heuristic · a subshell wrap
of the body · reading the hook file for the gate command · running the verifier
at session start · a record written by the verifier alone · a post-tool hook on
harnesses without `SessionStart` · a hardcoded `memory/` in a step that opens
the store · deriving the path from `.gitmodules` in each call that uses it ·
taking the path from the directory the harness memory instructions name ·
deriving the path in prose that only names the store · moving Claude Code's
auto-memory directory aside on a re-run.

---

## The Install Command

`/gitlore:install` — one-time setup, idempotent.

Precondition: must run from the **main worktree** (repo root). In a linked
worktree the memory submodule is typically unchecked-out, so submodule git ops
would silently escape to the parent repo — staging the parent's HEAD as the
memory gitlink and creating branches in the parent. `run.sh` aborts when the
per-worktree git dir differs from the common git dir. As a second line of
defense, `init-submodule.sh` refuses to stage the gitlink when the memory path
has no `.git` (registered but not checked out).

1. Check `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`; if unset, warn and offer to
   enable it (required for sub-agent-based resolve).
2. Take the memory path `.gitmodules` records, without asking; otherwise prompt
   for it (default: `memory`). If the path exists with unrelated content, refuse
   and prompt for an alternative. `run.sh` given no path takes the recorded one,
   and refuses any other before writing anything, with the command to run
   instead: a second store's git directory would be copied over the first one's
   in `.git/modules/gitlore-memory`.
3. Unless the store already has a real origin, which a re-run keeps without
   asking, display install-time disclosure: proposed memory remote name, owner
   (the account `gh` is logged in as, so an organisation's repository goes
   through url mode), visibility (inherited from parent), and notice that memory
   may contain session context. Await acknowledgement (informational, not a hard
   gate).
4. Create the memory remote with explicit D8 confirmation — see
   [memory-remote.md](memory-remote.md). `gh repo create` (or
   provider-appropriate method) runs. If the parent has no remote and the user
   gives no url, the command picks local-only mode.
5. `git init <path>` — a plain repository at the memory path, not a clone and
   not `git submodule add`. The remote of step 4 is not used here. Before it, a
   `.git/modules/gitlore-memory` with no `.gitmodules` entry and no gitfile at
   the path (a removed submodule's leftover) stops the install with the
   directory named and the `rm -rf` or move that clears it, because step 7's
   absorb would copy the new git directory over it.
6. Seed memory content inside the submodule worktree:
   - If existing auto-memory exists at `<config>/projects/<hash>/memory/`
     (`<config>` is `$CLAUDE_CONFIG_DIR`, else `~/.claude`) and holds anything,
     copy it in. No dir, an empty one, or a migration stub copies nothing, the
     last because the stub's own text says not to add memory where it sits.
     After a copy the directory holds the stub alone.
   - Then scaffold a `MEMORY.md` index file if the store has none — as owed to a
     migration that carried facts but no index as to a store with nothing to
     migrate. A store with no root index composes nothing, no index check guards
     it, and Claude Code loads no memory from it; the scaffold is never skipped,
     and a migrated index is never written over.
7. `git -C <memory-path> add -A && git -C <memory-path> commit -m "Initial memory"`
   — non-empty initial commit; install is git-atomic. The store's local exclude
   then takes the sandbox-mask block, once the commit holds whatever the
   migration brought, so a later commit in the same session stages no mask (D89,
   in [session-decisions.md](session-decisions.md)). The gitdir is then absorbed
   by hand, as `git submodule add` would: `<path>/.git` moves to
   `.git/modules/gitlore-memory`, a gitfile pointer replaces it, and
   `core.worktree` is set in the module config. `.gitmodules` gets the
   `gitlore-memory` entry with a local placeholder URL, and the parent index
   gets `.gitmodules` and the gitlink (mode 160000, written with
   `git update-index --cacheinfo`).
8. Create the `live` branch at the initial commit and check the worktree out
   detached at it (the branch model — `live` is never checked out as a branch).
9. If a remote was created, `git -C <memory-path> push origin live` so the
    parent's submodule pointer is reachable upstream.
10. Write `gitlore.enabled: true` to `.claude/settings.json`; a
    `gitlore.precommitCommand` left by an earlier install is deleted.
11. Emit the memory redirect launcher — `.gitlore/bin/claude` plus the `.envrc`
    `PATH_add` line, both staged for commit — then activate it: `direnv allow`
    when direnv is available (non-fatal; a read-only direnv dir is not a
    blocker), otherwise `global-shim.sh`. Does **not** write
    `autoMemoryDirectory` to any settings file; the launcher injects it at
    launch (D10).
12. Write `gitlore.hooksDir` (abs path to plugin hooks) to local git config.
13. The installing agent wires the repository's own hook system to run
    `"$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"`, the wrapper
    `run.sh` emits ([hook-wrappers.md](hook-wrappers.md)), from the contract in
    `commands/install.md` (D103): the gate runs on every push, gets git's ref
    lines on stdin whole and the hook's arguments, and its failure fails the
    hook. Whatever else runs in the hook reads the same ref lines from a saved
    copy. An existing gate call, wired or in an uninstalled tracked source, is
    installed or fixed, never doubled. The agent asks before writing a hook
    outside the repository. With no hook, it writes one. `run.sh` wires none.
    Done is `gitlore-verify-hook` exiting 0, which records the pass (D104). The
    loop ends short of that in two cases: a check of the user's own hook fails,
    which the agent reports with its wiring left in place, or the repository has
    no commit yet, and the user runs the verifier after the first one.
14. Leave changed and created files of the working tree staged for the user to
    commit.
15. When step 6 migrated real facts — announced as
    `gitlore: migrated auto-memory from <src> into <path>`, which a store that
    only scaffolds does not print — the command holds the migrated store against
    the `memory-writing` skill and applies what it finds (D48). Those edits are
    memory content, so they stay uncommitted and reach the user through FR11
    when memory is next committed.

Idempotency rules for re-runs: existing submodule → verify and skip creation,
and write the sandbox-mask exclude block into memory and its tiers when their
exclude lacks it (D89); existing settings keys → overwrite only if value
differs; migration → only a first install copies, and a re-run leaves Claude
Code's auto-memory directory as it is when it holds anything, saying nothing
about it, writes the stub into an empty one and creates no missing one —
`SessionStart` is what reports files left there
([session.md](session.md#files-in-the-default-directory)); a hook the verifier
passes → left as it is; existing remote → skip creation, and repair a
placeholder `.gitmodules` url under a real origin by recording origin's https
form and staging it. A partial install (user aborted mid-flow) is recovered by
re-running.

## Decisions — D45, D85, D103, D104

Why `SessionStart` wires no hook, why agent-facing text takes the store's path
from the line `SessionStart` names it in, and why an agent wires the `pre-push`
hook and a probe push judges it, and how a clone nobody wired is noticed.

**D45 — `SessionStart` runs no command the repository supplies and wires no hook
of the repository's**

Whatever a tracked file names arrives with every clone, and `gitlore.enabled` is
itself tracked, so running it would execute the clone's choice before the user
had read anything: an arbitrary-code path open to a contributor, a compromised
upstream or a careless hand edit. A hook manager's installer is the same path
one step removed, since it wires hooks whose content the clone controls
(`npm install` runs the repository's own `prepare` script and its dependencies'
install scripts). `SessionStart` therefore writes only gitlore's own wrapper
into the git common dir and leaves the repository's hook system to install
(D103).

The cost is that a fresh clone is not wired by opening it. A hook under
`.git/hooks` is untracked and does not travel, and a tracked hook source or
manager config still needs whatever installs it in that clone. `SessionStart`
does not re-create such a hook: parent pushes from the clone publish no memory
until it is wired, which re-running `/gitlore:install` does, and `SessionStart`
reports the missing record (D104).

**D85 — Agent-facing text takes the memory store's path from the session-start
line**

The install prompts for the store's path (step 2 above), so a store sits where
the user put it. The SessionStart additionalContext carries one line,
`gitlore: the memory store is at <absolute path>; skills and commands that open it or run a command on it use this path.`,
every session. A subagent gets the same path in its own line from the
`SubagentStart` hook (D87). The line's other emitters name the path by their own
convention: a dispatch brief, and the `AGENTS.md` line `scripts/vibe/install.sh`
writes before the first Mistral Vibe session (D91), carry it
**relative to the repository root**, every session's working directory. A skill
or command step that runs a command on the store, or opens a file in it, takes
the path from that line and pastes it into each call that uses it. A shell
binding does not survive to the next Bash call, so a name bound in one fenced
block is empty in the next and `git -C ""` runs silently in the wrong
repository. A hardcoded `memory/` in such a step goes wrong the same silent way
in a repo that chose another path: the command succeeds against a directory that
is not the store, or fails on a missing one with nothing naming the real one.
Deriving the path from `.gitmodules` in each call costs a Bash call per step for
a value fixed for the whole session, and the harness memory instructions name
the directory only in a session's own context. A subagent's context has no
harness memory section and no SessionStart output, hence its own line. Prose
that names the default location, as a noun rather than as a path to act on,
keeps `memory/`: it is the common case and naming the path would cost the reader
a lookup for nothing.

**D103 — The install agent wires the `pre-push` hook from a contract; a probe
push verifies it**

Repositories run `pre-push` through any hook system or a hand-written script,
and a body can leave the gate unreached in many shapes: an `exit`, an `exec`, a
function, a conditional, a read that drains stdin. Such a miss is silent: the
push passes and memory is never published. So the install states what the hook
has to do, the installing agent edits whatever system it finds, and the result
is judged by what a push does, which covers every shape the push goes through
without parsing any of them. The script decides whether the wiring holds and the
agent does the editing (D7).

`gitlore-verify-hook` pushes a throwaway ref of `HEAD` to a temporary bare
repository through the hooks git really runs, `core.hooksPath` and linked
worktrees included, with `GITLORE_VERIFY_HOOK` naming a file. `pre-push` then
writes its stdin and arguments there and exits 0 before doing anything else. The
temporary remote borrows the repository's common object directory through
`objects/info/alternates` and accepts shallow updates, so the probe push sends
only commits no ref reaches, and works from shallow clones and from offline
partial clones when a ref reaches `HEAD`. The verifier fails, naming which, when
`HEAD` names no commit, gitlore's hooks directory is not installed, the probe
push fails, no executable hook exists, the gate is not reached, its stdin is
empty or its stdin lacks the pushed ref line. The user's own hooks run for real
during the probe.

It observes one push. Argument forwarding, propagation of the gate's exit status
and a path the probe push does not take rest on the contract alone.

The contract is part of `commands/install.md`, a Claude Code slash command.
Mistral Vibe loads no slash commands ([vibe-platform.md](vibe-platform.md)), so
a Vibe agent is not given it.

**D104 — A clone records that its gate has run, and `SessionStart` reports a
clone with no record**

A clone whose `pre-push` hook does not reach the gate pushes code and publishes
no memory, with nothing printed. What a clone's hook does is known only from a
run of it, so the runs leave the evidence: the clone-local git config key
`gitlore.hookVerified`, whose presence is the signal. `pre-push` writes it once
it holds git's ref lines, so a hook that drained stdin records nothing, and a
refused write never fails the push. `gitlore-verify-hook` writes it after every
assertion has passed; when the write fails, as in a command sandbox, it fails
instead of reporting ok, since the install takes its success as done.

`SessionStart` reports an absent key on both channels and claims only that there
is no record: a wired clone holds none until it pushes a ref or passes the
verifier. Its remedy for a wired clone is the verifier, which records a pass or
names the fault; a push is not offered, since one records nothing from a command
sandbox or behind a hook that drained stdin. There is no off switch.

The record is never withdrawn: a hook removed or overwritten after it is written
is not noticed.

## Rejected alternatives

**Reading the hook file for the gate command.** A hook manager reaches the gate
through its own configuration, and an `exit` ahead of the call leaves the
command in the file and unreached (D104).

**Guarding the gate line in the tracked hook file.**
`[ ! -x gate ] || gate "$@"` would stop the push failing with `not found` for a
teammate without gitlore, for CI, and for a fresh clone before its first
session, all of which lack the wrapper. It would also skip publication silently
on a machine where gitlore is installed and the wrapper is missing, which is the
failure the gate exists to prevent. The unguarded line is kept: it fails loudly
on those three, and nowhere does a push go out unpublished (D103).

**Running the verifier at session start.** It runs the user's hooks, which the
clone supplies (D45, D104).

**A record written by the verifier alone.** A clone already wired would be
reported until someone ran the verifier, though its pushes publish memory
(D104).

**A post-tool hook on harnesses without `SessionStart`.** It would repeat the
report from a point that fires on every tool call, to stand in for a session
start the harness lacks (D104).

**Running a setup command the repository names at session start.** It lets a
user wire any manager by naming its installer in a tracked file, which makes
that file an execution vector (D45).

**Running a hook manager's installer at session start.** An allow-list of
installers keeps the clone from choosing the command, but the installer still
wires hooks the clone controls, without the person who cloned asking for it
(D45).

**A strictly non-empty initial commit at install.** Install passes
`--allow-empty` as a safety net: the commit normally carries migrated
auto-memory or a `MEMORY.md` scaffold, but a prior failed install can leave the
migration source a stub, and a hard failure there helps nobody.

**Moving Claude Code's auto-memory directory aside on a re-run.** A
`memory.set-aside-<n>` sibling only renames the files: they still wait for a
review, and install sees them only when someone re-runs it. Every `SessionStart`
looks, so install leaves the directory alone.

**A separate `gitlore.memoryPath` config key.** `.gitmodules` plus the fixed
submodule name `gitlore-memory` is already canonical; a second source is a
divergence risk.

**Per-manager wiring scripts.** Each manager is its own syntax and stdin
behaviour to code and to test against the real tool, merging YAML configs adds a
parser to the install surface, and a system with no script is left unwired
(D103).

**Refusing by an `exec` heuristic.** Reading a hook body for lines that would
make an appended gate unreachable has to anticipate every shell shape
(`exec 9>lock && exec npm test`, a trailing `exit 0`, an `exec` inside a
function). A miss is silent and a false positive refuses a sound hook (D103).

**A subshell wrap of the body.** `( body ) || exit $?` ahead of the gate
rewrites the user's control flow and changes what an `exit 0` meant as "skip the
rest" (D103).
